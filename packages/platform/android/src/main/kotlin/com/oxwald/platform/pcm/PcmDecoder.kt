package com.oxwald.platform.pcm

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.ThreadFactory
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicInteger

/**
 * Decodes a window of an audio file to float PCM with MediaExtractor + MediaCodec (§7.1 step 1). Only the requested
 * window is decoded: the extractor seeks to the previous sync sample, frames before the start are dropped
 * ([PcmWindow.slice]) and decoding stops once the window is full. Runs on a small background pool; results are
 * delivered on the main thread.
 */
class PcmDecoder(threads: Int = 2, private val timeoutMs: Long = DEFAULT_TIMEOUT_MS) {
    private val main = Handler(Looper.getMainLooper())
    private val pool: ExecutorService = Executors.newFixedThreadPool(threads, BackgroundThreads)

    fun decode(path: String, startMs: Long, durationMs: Long, callback: (Result<Map<String, Any>>) -> Unit) {
        pool.execute {
            val r = runCatching { decodeBlocking(path, PcmWindow.of(startMs, durationMs)).toWire() }
            main.post { callback(r) }
        }
    }

    fun dispose() {
        pool.shutdownNow()
    }

    /** Blocking decode; throws [PcmDecodeException] / [IllegalArgumentException]. */
    fun decodeBlocking(path: String, window: PcmWindow): PcmAccumulator {
        if (!File(path).isFile) throw PcmDecodeException("not_found", "Not a file: $path")
        val deadline = System.nanoTime() + timeoutMs * 1_000_000
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            try {
                extractor.setDataSource(path)
            } catch (e: Exception) {
                throw PcmDecodeException("unsupported", "Cannot open $path: ${e.message}")
            }
            val track = (0 until extractor.trackCount).firstOrNull { i ->
                extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: throw PcmDecodeException("unsupported", "No audio track in $path")
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val mime = format.getString(MediaFormat.KEY_MIME)!!
            if (Build.VERSION.SDK_INT >= 24) {
                // A hint: decoders that support float output skip the 16-bit round trip; others ignore it.
                format.setInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_FLOAT)
            }
            codec = try {
                MediaCodec.createDecoderByType(mime).apply { configure(format, null, null, 0) }
            } catch (e: Exception) {
                throw PcmDecodeException("unsupported", "No decoder for $mime: ${e.message}")
            }
            codec.start()
            extractor.seekTo(window.startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            return run(extractor, codec, format, window, deadline)
        } finally {
            codec?.let { c ->
                runCatching { c.stop() }
                runCatching { c.release() }
            }
            extractor.release()
        }
    }

    private fun run(
        extractor: MediaExtractor,
        codec: MediaCodec,
        trackFormat: MediaFormat,
        window: PcmWindow,
        deadline: Long,
    ): PcmAccumulator {
        val info = MediaCodec.BufferInfo()
        var sampleRate = trackFormat.intOr(MediaFormat.KEY_SAMPLE_RATE, 0)
        var channels = trackFormat.intOr(MediaFormat.KEY_CHANNEL_COUNT, 0)
        var encoding = runCatching { codec.outputFormat }.getOrNull()?.let { f ->
            PcmEncoding.fromAndroid(f.intOrNull(MediaFormat.KEY_PCM_ENCODING))
        } ?: PcmEncoding.PCM_16BIT
        var acc: PcmAccumulator? = null
        var inputDone = false
        while (true) {
            if (System.nanoTime() > deadline) throw TimeoutException("Decoding timed out")
            if (Thread.currentThread().isInterrupted) throw InterruptedException()
            if (!inputDone) {
                val inIndex = codec.dequeueInputBuffer(DEQUEUE_TIMEOUT_US)
                if (inIndex >= 0) {
                    val buf = codec.getInputBuffer(inIndex)!!
                    val size = extractor.readSampleData(buf, 0)
                    // Past the window end (plus decoder delay slack) there is nothing more to feed.
                    if (size < 0 || extractor.sampleTime > window.endUs + END_SLACK_US) {
                        codec.queueInputBuffer(inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        codec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }
            val outIndex = codec.dequeueOutputBuffer(info, DEQUEUE_TIMEOUT_US)
            when {
                outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    val f = codec.outputFormat
                    sampleRate = f.intOr(MediaFormat.KEY_SAMPLE_RATE, sampleRate)
                    channels = f.intOr(MediaFormat.KEY_CHANNEL_COUNT, channels)
                    encoding = PcmEncoding.fromAndroid(f.intOrNull(MediaFormat.KEY_PCM_ENCODING))
                    acc?.let { a ->
                        if (a.frames > 0 && (a.sampleRate != sampleRate || a.channels != channels)) {
                            throw PcmDecodeException("decode_failed", "Output format changed mid-stream")
                        }
                    }
                }
                outIndex >= 0 -> {
                    val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                    if (info.size > 0) {
                        if (sampleRate <= 0 || channels <= 0) {
                            throw PcmDecodeException("decode_failed", "Unknown sample rate / channel count")
                        }
                        val a = acc ?: PcmAccumulator(sampleRate, channels, window.targetFrames(sampleRate))
                            .also { acc = it }
                        val buf = codec.getOutputBuffer(outIndex)!!
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        a.append(buf, encoding, info.presentationTimeUs, window)
                    }
                    codec.releaseOutputBuffer(outIndex, false)
                    val done = acc?.isFull == true
                    if (eos || done) {
                        return acc ?: PcmAccumulator(maxOf(sampleRate, 0), maxOf(channels, 0), 0)
                    }
                }
            }
        }
    }

    private fun MediaFormat.intOrNull(key: String): Int? = if (containsKey(key)) getInteger(key) else null

    private fun MediaFormat.intOr(key: String, fallback: Int): Int = intOrNull(key) ?: fallback

    private object BackgroundThreads : ThreadFactory {
        private val n = AtomicInteger()

        override fun newThread(r: Runnable) = Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
            r.run()
        }, "oxwald-pcm-${n.incrementAndGet()}").apply { isDaemon = true }
    }

    companion object {
        const val DEFAULT_TIMEOUT_MS = 20_000L
        private const val DEQUEUE_TIMEOUT_US = 10_000L
        private const val END_SLACK_US = 500_000L
    }
}
