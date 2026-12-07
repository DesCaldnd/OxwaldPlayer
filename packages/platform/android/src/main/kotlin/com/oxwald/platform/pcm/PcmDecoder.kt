package com.oxwald.platform.pcm

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.util.Log
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.ThreadFactory
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicInteger

/**
 * Decodes windows of an audio file to float PCM with MediaExtractor + MediaCodec (§7.1 step 1). One extractor and one
 * codec serve all windows of a call ([decodeWindows]); between windows the codec is `flush()`ed, not re-created. For
 * every window the extractor seeks to just before the start (landing is verified: a container without a seek table is
 * skipped forward with cheap `advance()` calls instead of decoding the audio), frames before the start are dropped
 * ([PcmWindow.slice]) and decoding stops once the window is full. Runs on a small background pool; results are
 * delivered on the main thread.
 */
class PcmDecoder(
    threads: Int = 2,
    private val windowTimeoutMs: Long = DEFAULT_WINDOW_TIMEOUT_MS,
    private val stallTimeoutMs: Long = DEFAULT_STALL_TIMEOUT_MS,
) {
    private val main = Handler(Looper.getMainLooper())
    private val pool: ExecutorService = Executors.newFixedThreadPool(threads, BackgroundThreads)

    fun decode(path: String, startMs: Long, durationMs: Long, callback: (Result<Map<String, Any>>) -> Unit) {
        pool.execute {
            val r = runCatching {
                decodeWindowsBlocking(path, listOf(PcmWindow.of(startMs, durationMs)), PcmOptions()).single().toWire()
            }
            main.post { callback(r) }
        }
    }

    /** Decodes all [windows] (`[startMs, durationMs]` pairs) of [path] in one pass; results keep the request order. */
    fun decodeWindows(
        path: String,
        windows: List<Pair<Long, Long>>,
        options: PcmOptions,
        callback: (Result<List<Map<String, Any>>>) -> Unit,
    ) {
        pool.execute {
            val r = runCatching {
                val ws = windows.map { PcmWindow.of(it.first, it.second) }
                decodeWindowsBlocking(path, ws, options).map { it.toWire() }
            }
            main.post { callback(r) }
        }
    }

    fun dispose() {
        pool.shutdownNow()
    }

    /** Blocking single-window decode, raw decoder layout; throws [PcmDecodeException] / [IllegalArgumentException]. */
    fun decodeBlocking(path: String, window: PcmWindow): PcmAccumulator = decodeAll(path, listOf(window)).single()

    /** Blocking batch decode with post-processing. */
    fun decodeWindowsBlocking(path: String, windows: List<PcmWindow>, options: PcmOptions): List<PcmChunk> =
        decodeAll(path, windows).map { it.process(options) }

    /**
     * Decodes with the float-output hint; when the output turns out not to be float (the hint was ignored but the
     * stale output format still claimed float) the file is decoded again without the hint, as 16-bit.
     */
    private fun decodeAll(path: String, windows: List<PcmWindow>): List<PcmAccumulator> =
        try {
            decodeAll(path, windows, floatHint = true)
        } catch (e: PcmFormatMismatch) {
            Log.w(TAG, "$path: ${e.message}; retrying without the float hint")
            decodeAll(path, windows, floatHint = false)
        }

    private fun decodeAll(path: String, windows: List<PcmWindow>, floatHint: Boolean): List<PcmAccumulator> {
        if (windows.isEmpty()) return emptyList()
        if (!File(path).isFile) throw PcmDecodeException("not_found", "Not a file: $path")
        val t0 = System.nanoTime()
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
            if (floatHint && Build.VERSION.SDK_INT >= 24) {
                // A hint: decoders that support float output skip the 16-bit round trip; others ignore it.
                format.setInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_FLOAT)
            }
            codec = try {
                MediaCodec.createDecoderByType(mime).apply { configure(format, null, null, 0) }
            } catch (e: Exception) {
                throw PcmDecodeException("unsupported", "No decoder for $mime: ${e.message}")
            }
            codec.start()
            // Before the first INFO_OUTPUT_FORMAT_CHANGED `outputFormat` may merely echo the configured input format
            // (including our float hint), so it is not trusted: the encoding is re-read from the codec when the first
            // data buffer arrives (see [run]) and, failing that, 16-bit (MediaCodec's default) is assumed.
            val state = StreamState(
                sampleRate = format.intOr(MediaFormat.KEY_SAMPLE_RATE, 0),
                channels = format.intOr(MediaFormat.KEY_CHANNEL_COUNT, 0),
                encoding = PcmEncoding.PCM_16BIT,
            )
            val tOpen = System.nanoTime()
            val out = ArrayList<PcmAccumulator>(windows.size)
            windows.forEachIndexed { i, w ->
                val tw = System.nanoTime()
                if (i > 0) codec.flush()
                val seekInfo = seek(extractor, w)
                val acc = run(extractor, codec, state, w, System.nanoTime() + windowTimeoutMs * 1_000_000)
                out += acc
                val fmt = "${acc.sampleRate} Hz, ${acc.channels} ch, ${acc.encoding ?: state.encoding}"
                if (acc.stats.suspicious) {
                    Log.w(TAG, "$path window $i ($fmt): non-finite samples replaced by 0 (${acc.stats})")
                }
                Log.d(TAG, "window $i start=${w.startUs / 1000}ms $fmt $seekInfo decode=${(System.nanoTime() - tw) / 1_000_000}ms")
            }
            Log.d(TAG, "open=${(tOpen - t0) / 1_000_000}ms total=${(System.nanoTime() - t0) / 1_000_000}ms ($mime)")
            return out
        } finally {
            codec?.let { c ->
                runCatching { c.stop() }
                runCatching { c.release() }
            }
            extractor.release()
        }
    }

    /** Positions the extractor just before [window]; returns a description for the log. */
    private fun seek(extractor: MediaExtractor, window: PcmWindow): String {
        val target = SeekPlan.target(window.startUs)
        extractor.seekTo(target, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        val landed = extractor.sampleTime
        var action = SeekPlan.decide(landed, target, window.startUs)
        var skipped = 0
        if (action == SeekAction.RESEEK_EARLIER) {
            extractor.seekTo(SeekPlan.earlierTarget(window.startUs), MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            action = SeekPlan.decide(extractor.sampleTime, target, window.startUs)
        }
        if (action == SeekAction.SKIP_FORWARD) {
            // No usable seek table: reading (not decoding) samples up to the target is cheap.
            while (extractor.sampleTime in 0 until target) {
                if (!extractor.advance()) break
                skipped++
            }
        }
        return "seek target=${target / 1000}ms landed=${landed / 1000}ms now=${extractor.sampleTime / 1000}ms " +
            "action=$action skipped=$skipped"
    }

    /** Stream properties learned so far; kept across windows because `flush()` does not repeat format changes. */
    private class StreamState(
        var sampleRate: Int,
        var channels: Int,
        var encoding: PcmEncoding,
        var formatSeen: Boolean = false,
    )

    private fun run(
        extractor: MediaExtractor,
        codec: MediaCodec,
        st: StreamState,
        window: PcmWindow,
        deadline: Long,
    ): PcmAccumulator {
        val info = MediaCodec.BufferInfo()
        var acc: PcmAccumulator? = null
        var inputDone = false
        var lastProgress = System.nanoTime()
        while (true) {
            val now = System.nanoTime()
            if (now > deadline) throw TimeoutException("Decoding timed out")
            if (now - lastProgress > stallTimeoutMs * 1_000_000) throw TimeoutException("Decoder stalled")
            if (Thread.currentThread().isInterrupted) throw InterruptedException()
            var progressed = false
            // Feed as many input buffers as are free (non-blocking) so the codec never starves.
            while (!inputDone) {
                val inIndex = codec.dequeueInputBuffer(0)
                if (inIndex < 0) break
                val buf = codec.getInputBuffer(inIndex)!!
                val size = extractor.readSampleData(buf, 0)
                val t = extractor.sampleTime
                // Past the window end (plus decoder delay slack) there is nothing more to feed.
                if (size < 0 || t > window.endUs + END_SLACK_US) {
                    codec.queueInputBuffer(inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    inputDone = true
                } else {
                    codec.queueInputBuffer(inIndex, 0, size, t, 0)
                    extractor.advance()
                }
                progressed = true
            }
            // Drain every ready output buffer; block briefly only when nothing was ready.
            var drained = false
            while (true) {
                val outIndex = codec.dequeueOutputBuffer(info, if (progressed || drained) 0 else DEQUEUE_TIMEOUT_US)
                if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val f = codec.outputFormat
                    st.sampleRate = f.intOr(MediaFormat.KEY_SAMPLE_RATE, st.sampleRate)
                    st.channels = f.intOr(MediaFormat.KEY_CHANNEL_COUNT, st.channels)
                    st.encoding = PcmEncoding.fromAndroid(f.intOrNull(MediaFormat.KEY_PCM_ENCODING))
                    st.formatSeen = true
                    acc?.let { a ->
                        if (a.frames > 0 && (a.sampleRate != st.sampleRate || a.channels != st.channels)) {
                            throw PcmDecodeException("decode_failed", "Output format changed mid-stream")
                        }
                    }
                    drained = true
                    continue
                }
                if (outIndex < 0) break // INFO_TRY_AGAIN_LATER (or deprecated buffers-changed)
                drained = true
                lastProgress = System.nanoTime()
                val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                if (info.size > 0) {
                    if (!st.formatSeen) {
                        // No format-change event: the format of a buffer that has been delivered is authoritative.
                        runCatching { codec.outputFormat }.getOrNull()?.let { f ->
                            st.sampleRate = f.intOr(MediaFormat.KEY_SAMPLE_RATE, st.sampleRate)
                            st.channels = f.intOr(MediaFormat.KEY_CHANNEL_COUNT, st.channels)
                            st.encoding = PcmEncoding.fromAndroid(f.intOrNull(MediaFormat.KEY_PCM_ENCODING))
                        }
                        st.formatSeen = true
                    }
                    if (st.sampleRate <= 0 || st.channels <= 0) {
                        throw PcmDecodeException("decode_failed", "Unknown sample rate / channel count")
                    }
                    val a = acc ?: PcmAccumulator(st.sampleRate, st.channels, window.targetFrames(st.sampleRate))
                        .also { acc = it }
                    val buf = codec.getOutputBuffer(outIndex)!!
                    buf.position(info.offset)
                    buf.limit(info.offset + info.size)
                    a.append(buf, st.encoding, info.presentationTimeUs, window)
                }
                codec.releaseOutputBuffer(outIndex, false)
                if (eos || acc?.isFull == true) {
                    return acc ?: PcmAccumulator(maxOf(st.sampleRate, 0), maxOf(st.channels, 0), 0)
                }
            }
            if (progressed) lastProgress = System.nanoTime()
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
        private const val TAG = "OxwaldPcm"

        /** Budget per window (not per call); a stalled codec is cut off after [DEFAULT_STALL_TIMEOUT_MS]. */
        const val DEFAULT_WINDOW_TIMEOUT_MS = 8_000L
        const val DEFAULT_STALL_TIMEOUT_MS = 3_000L
        private const val DEQUEUE_TIMEOUT_US = 10_000L
        private const val END_SLACK_US = 500_000L
    }
}
