package com.oxwald.platform.pcm

import java.io.FileNotFoundException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.ceil
import java.util.concurrent.TimeoutException
import kotlin.math.roundToLong

/** Typed decode failure; [code] is the channel error code. */
class PcmDecodeException(val code: String, message: String) : Exception(message)

object PcmErrors {
    /** Channel error code for a decode failure. */
    fun code(t: Throwable): String = when (t) {
        is PcmDecodeException -> t.code
        is IllegalArgumentException -> "bad_args"
        is TimeoutException -> "timeout"
        is FileNotFoundException -> "not_found"
        is UnsupportedOperationException -> "unsupported"
        else -> "decode_failed"
    }
}

/** The decode window `[startUs, startUs + durationUs)`; the duration is capped at [MAX_DURATION_MS]. */
data class PcmWindow(val startUs: Long, val durationUs: Long) {
    val endUs: Long get() = startUs + durationUs

    /** Frames the window spans at [sampleRate]. */
    fun targetFrames(sampleRate: Int): Int = (durationUs * sampleRate / 1_000_000.0).roundToLong().toInt()

    /**
     * Part of a decoded buffer (first frame at [ptsUs], [frames] frames) that falls into the window, given that
     * [alreadyTaken] frames have been kept so far: `(skipFrames, takeFrames)`. Frames before the window start are
     * dropped (the extractor seeks to the previous sync sample); the end is a frame count, not a timestamp, so
     * presentation-time jitter between buffers cannot open gaps or duplicate frames.
     */
    fun slice(ptsUs: Long, frames: Int, sampleRate: Int, alreadyTaken: Int): Pair<Int, Int> {
        if (frames <= 0 || sampleRate <= 0) return 0 to 0
        val remaining = targetFrames(sampleRate) - alreadyTaken
        if (remaining <= 0) return frames to 0
        val skip = if (alreadyTaken > 0 || ptsUs >= startUs) {
            0
        } else {
            ceil((startUs - ptsUs) * sampleRate / 1_000_000.0 - EPSILON).toLong().coerceIn(0, frames.toLong()).toInt()
        }
        return skip to minOf(frames - skip, remaining)
    }

    companion object {
        const val MAX_DURATION_MS = 12_000
        private const val EPSILON = 1e-6

        /** Validates the request; throws [IllegalArgumentException] for a negative start or non-positive duration. */
        fun of(startMs: Long, durationMs: Long): PcmWindow {
            require(startMs >= 0) { "startMs must be >= 0" }
            require(durationMs > 0) { "durationMs must be > 0" }
            return PcmWindow(startMs * 1000, minOf(durationMs, MAX_DURATION_MS.toLong()) * 1000)
        }
    }
}

/** `android.media.AudioFormat` PCM encodings (constants copied so this file stays plain JVM). */
enum class PcmEncoding(val wire: Int, val bytesPerSample: Int) {
    PCM_16BIT(2, 2),
    PCM_8BIT(3, 1),
    PCM_FLOAT(4, 4),
    PCM_24BIT_PACKED(21, 3),
    PCM_32BIT(22, 4);

    companion object {
        /** Missing KEY_PCM_ENCODING means 16-bit (MediaCodec's default). */
        fun fromAndroid(value: Int?): PcmEncoding {
            if (value == null) return PCM_16BIT
            return entries.firstOrNull { it.wire == value }
                ?: throw UnsupportedOperationException("Unsupported PCM encoding $value")
        }
    }
}

/** Converts decoder output to interleaved floats in [-1, 1] (channel layout is kept as the decoder delivers it). */
object PcmConvert {
    /**
     * Reads frames `[skipFrames, skipFrames + takeFrames)` of [src] (little-endian, from its position) into [dest] at
     * [destOffset] (in samples). Returns the number of samples written.
     */
    fun toFloat(
        src: ByteBuffer,
        encoding: PcmEncoding,
        channels: Int,
        skipFrames: Int,
        takeFrames: Int,
        dest: FloatArray,
        destOffset: Int,
    ): Int {
        if (takeFrames <= 0) return 0
        val b = src.duplicate().order(ByteOrder.LITTLE_ENDIAN)
        val frameBytes = encoding.bytesPerSample * channels
        b.position(src.position() + skipFrames * frameBytes)
        val n = takeFrames * channels
        var o = destOffset
        when (encoding) {
            PcmEncoding.PCM_16BIT -> repeat(n) { dest[o++] = b.short / 32768f }
            PcmEncoding.PCM_8BIT -> repeat(n) { dest[o++] = ((b.get().toInt() and 0xFF) - 128) / 128f }
            PcmEncoding.PCM_FLOAT -> repeat(n) { dest[o++] = b.float.coerceIn(-1f, 1f) }
            PcmEncoding.PCM_24BIT_PACKED -> repeat(n) {
                val lo = b.get().toInt() and 0xFF
                val mid = b.get().toInt() and 0xFF
                val hi = b.get().toInt() // sign-extends
                dest[o++] = ((hi shl 16) or (mid shl 8) or lo) / 8388608f
            }
            PcmEncoding.PCM_32BIT -> repeat(n) { dest[o++] = (b.int / 2147483648.0).toFloat() }
        }
        return n
    }

    /** Frames in a buffer of [bytes] bytes. */
    fun framesIn(bytes: Int, encoding: PcmEncoding, channels: Int): Int =
        if (channels <= 0) 0 else bytes / (encoding.bytesPerSample * channels)
}

/** Collects interleaved float frames up to a fixed capacity and serializes them for the channel. */
class PcmAccumulator(val sampleRate: Int, val channels: Int, capacityFrames: Int) {
    private val data = FloatArray(maxOf(0, capacityFrames) * channels)
    var frames: Int = 0
        private set

    val capacityFrames: Int get() = if (channels == 0) 0 else data.size / channels
    val isFull: Boolean get() = frames >= capacityFrames

    /** Appends the window's part of one decoded buffer; returns the frames kept. */
    fun append(src: ByteBuffer, encoding: PcmEncoding, ptsUs: Long, window: PcmWindow): Int {
        val available = PcmConvert.framesIn(src.remaining(), encoding, channels)
        val (skip, take) = window.slice(ptsUs, available, sampleRate, frames)
        val kept = minOf(take, capacityFrames - frames)
        PcmConvert.toFloat(src, encoding, channels, skip, kept, data, frames * channels)
        frames += kept
        return kept
    }

    fun samples(): FloatArray = data.copyOf(frames * channels)

    /** Little-endian IEEE-754 floats (Dart views them as a Float32List). */
    fun toLittleEndianBytes(): ByteArray {
        val out = ByteBuffer.allocate(frames * channels * 4).order(ByteOrder.LITTLE_ENDIAN)
        out.asFloatBuffer().put(data, 0, frames * channels)
        return out.array()
    }

    fun toWire(): Map<String, Any> =
        mapOf("pcm" to toLittleEndianBytes(), "sampleRate" to sampleRate, "channels" to channels)
}
