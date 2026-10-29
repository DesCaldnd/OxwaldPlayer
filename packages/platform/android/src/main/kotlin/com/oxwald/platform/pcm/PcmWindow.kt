package com.oxwald.platform.pcm

import java.io.FileNotFoundException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.sin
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

/** Counts of samples [PcmConvert] had to repair; [nonFinite] were NaN / Inf (written as 0), [clipped] were beyond ±1. */
class PcmStats {
    var samples: Long = 0
    var nonFinite: Long = 0
    var clipped: Long = 0

    /** True when more than [WARN_FRACTION] of the samples were not finite. */
    val suspicious: Boolean get() = samples > 0 && nonFinite > samples * WARN_FRACTION

    fun add(other: PcmStats) {
        samples += other.samples
        nonFinite += other.nonFinite
        clipped += other.clipped
    }

    override fun toString() = "samples=$samples nonFinite=$nonFinite clipped=$clipped"

    companion object {
        const val WARN_FRACTION = 0.001
    }
}

/** Decoder output that cannot be what the reported encoding says (e.g. integer PCM read as float). */
class PcmFormatMismatch(message: String) : Exception(message)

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
        stats: PcmStats? = null,
    ): Int {
        if (takeFrames <= 0) return 0
        val b = src.duplicate().order(ByteOrder.LITTLE_ENDIAN)
        val frameBytes = encoding.bytesPerSample * channels
        b.position(src.position() + skipFrames * frameBytes)
        val n = takeFrames * channels
        var o = destOffset
        var left = n
        when (encoding) {
            PcmEncoding.PCM_16BIT -> {
                val sb = b.asShortBuffer()
                val tmp = ShortArray(minOf(CHUNK, n))
                while (left > 0) {
                    val k = minOf(left, tmp.size)
                    sb.get(tmp, 0, k)
                    for (i in 0 until k) dest[o + i] = tmp[i] * INV_16
                    o += k
                    left -= k
                }
            }
            PcmEncoding.PCM_8BIT -> {
                val tmp = ByteArray(minOf(CHUNK, n))
                while (left > 0) {
                    val k = minOf(left, tmp.size)
                    b.get(tmp, 0, k)
                    for (i in 0 until k) dest[o + i] = ((tmp[i].toInt() and 0xFF) - 128) / 128f
                    o += k
                    left -= k
                }
            }
            PcmEncoding.PCM_FLOAT -> {
                b.asFloatBuffer().get(dest, o, n)
                sanitize(dest, o, n, stats)
            }
            PcmEncoding.PCM_24BIT_PACKED -> {
                val tmp = ByteArray(minOf(CHUNK, n) * 3)
                while (left > 0) {
                    val k = minOf(left, tmp.size / 3)
                    b.get(tmp, 0, k * 3)
                    for (i in 0 until k) {
                        val lo = tmp[i * 3].toInt() and 0xFF
                        val mid = tmp[i * 3 + 1].toInt() and 0xFF
                        val hi = tmp[i * 3 + 2].toInt() // sign-extends
                        dest[o + i] = ((hi shl 16) or (mid shl 8) or lo) / 8388608f
                    }
                    o += k
                    left -= k
                }
            }
            PcmEncoding.PCM_32BIT -> {
                val ib = b.asIntBuffer()
                val tmp = IntArray(minOf(CHUNK, n))
                while (left > 0) {
                    val k = minOf(left, tmp.size)
                    ib.get(tmp, 0, k)
                    for (i in 0 until k) dest[o + i] = (tmp[i] / 2147483648.0).toFloat()
                    o += k
                    left -= k
                }
            }
        }
        return n
    }

    /** Replaces NaN / Inf by 0 and clamps to [-1, 1] (NaN fails every comparison, so it is tested explicitly). */
    fun sanitize(x: FloatArray, from: Int, count: Int, stats: PcmStats? = null) {
        var bad = 0L
        var clipped = 0L
        for (i in from until from + count) {
            val v = x[i]
            if (v.isNaN() || v.isInfinite()) {
                x[i] = 0f
                bad++
            } else if (v > 1f) {
                x[i] = 1f
                clipped++
            } else if (v < -1f) {
                x[i] = -1f
                clipped++
            }
        }
        if (stats != null) {
            stats.samples += count
            stats.nonFinite += bad
            stats.clipped += clipped
        }
    }

    private const val CHUNK = 4096
    private const val INV_16 = 1f / 32768f

    /** Frames in a buffer of [bytes] bytes. */
    fun framesIn(bytes: Int, encoding: PcmEncoding, channels: Int): Int =
        if (channels <= 0) 0 else bytes / (encoding.bytesPerSample * channels)
}

/** Collects interleaved float frames up to a fixed capacity and serializes them for the channel. */
class PcmAccumulator(val sampleRate: Int, val channels: Int, capacityFrames: Int) {
    private val data = FloatArray(maxOf(0, capacityFrames) * channels)
    var frames: Int = 0
        private set

    /** Repairs done while converting float PCM (see [PcmStats]). */
    val stats = PcmStats()

    /** Encoding of the last appended buffer (for the log / wire). */
    var encoding: PcmEncoding? = null
        private set

    val capacityFrames: Int get() = if (channels == 0) 0 else data.size / channels
    val isFull: Boolean get() = frames >= capacityFrames

    /** Appends the window's part of one decoded buffer; returns the frames kept. */
    fun append(src: ByteBuffer, encoding: PcmEncoding, ptsUs: Long, window: PcmWindow): Int {
        val available = PcmConvert.framesIn(src.remaining(), encoding, channels)
        val (skip, take) = window.slice(ptsUs, available, sampleRate, frames)
        val kept = minOf(take, capacityFrames - frames)
        val from = frames * channels
        val repairedBefore = stats.nonFinite + stats.clipped
        PcmConvert.toFloat(src, encoding, channels, skip, kept, data, from, stats)
        // Integer PCM mistaken for float shows up as NaN / Inf / huge values in the very first buffer.
        val repaired = stats.nonFinite + stats.clipped - repairedBefore
        if (this.encoding == null && encoding == PcmEncoding.PCM_FLOAT && repaired > kept.toLong() * channels / 100) {
            throw PcmFormatMismatch("Decoder output is not float PCM ($stats)")
        }
        this.encoding = encoding
        frames += kept
        return kept
    }

    fun samples(): FloatArray = data.copyOf(frames * channels)

    /** Applies [options] (downmix, anti-aliased decimation) and returns the result for the wire. */
    fun process(options: PcmOptions): PcmChunk {
        var out = if (data.size == frames * channels) data else data.copyOf(frames * channels)
        var ch = channels
        var rate = sampleRate
        if (options.mono && ch > 1) {
            out = PcmDownmix.toMono(out, frames, ch)
            ch = 1
        }
        if (options.targetSampleRate in 1 until rate) {
            out = PcmResample.decimate(out, ch, rate, options.targetSampleRate)
            rate = options.targetSampleRate
        }
        return PcmChunk(out, rate, ch, encoding, stats)
    }

    /** Little-endian IEEE-754 floats (Dart views them as a Float32List). */
    fun toLittleEndianBytes(): ByteArray {
        val out = ByteBuffer.allocate(frames * channels * 4).order(ByteOrder.LITTLE_ENDIAN)
        out.asFloatBuffer().put(data, 0, frames * channels)
        return out.array()
    }

    fun toWire(): Map<String, Any> =
        mapOf(
            "pcm" to toLittleEndianBytes(),
            "sampleRate" to sampleRate,
            "channels" to channels,
            "encoding" to (encoding?.name ?: "none"),
            "nonFinite" to stats.nonFinite.toInt(),
        )
}

/** Optional native post-processing that shrinks the channel payload: mono downmix and decimation (never upsamples). */
data class PcmOptions(val mono: Boolean = false, val targetSampleRate: Int = 0)

/** Processed samples ready for the channel. */
class PcmChunk(
    val samples: FloatArray,
    val sampleRate: Int,
    val channels: Int,
    val sourceEncoding: PcmEncoding? = null,
    val stats: PcmStats = PcmStats(),
) {
    /** Wire map; `encoding` / `nonFinite` describe the decoder output before downmix (for the analysis log). */
    fun toWire(): Map<String, Any> {
        val out = ByteBuffer.allocate(samples.size * 4).order(ByteOrder.LITTLE_ENDIAN)
        out.asFloatBuffer().put(samples)
        return mapOf(
            "pcm" to out.array(),
            "sampleRate" to sampleRate,
            "channels" to channels,
            "encoding" to (sourceEncoding?.name ?: "none"),
            "nonFinite" to stats.nonFinite.toInt(),
        )
    }
}

object PcmDownmix {
    /** Averages the channels of interleaved [src] (`frames * channels` samples) into a mono array. */
    fun toMono(src: FloatArray, frames: Int, channels: Int): FloatArray {
        if (channels <= 1) return src.copyOf(frames)
        val out = FloatArray(frames)
        if (channels == 2) {
            for (i in 0 until frames) out[i] = (src[2 * i] + src[2 * i + 1]) * 0.5f
        } else {
            val inv = 1f / channels
            var k = 0
            for (i in 0 until frames) {
                var sum = 0f
                for (c in 0 until channels) sum += src[k++]
                out[i] = sum * inv
            }
        }
        return out
    }
}

/** Windowed-sinc (Blackman) low-pass + decimation to a lower rate; table-driven so it costs a few MACs per tap. */
object PcmResample {
    private const val ZEROS = 16 // sinc lobes on each side
    private const val RES = 256 // table entries per input sample
    private const val CUTOFF = 0.97 // fraction of the output Nyquist kept

    /** Output frame count for [inFrames] frames at [srcRate] decimated to [dstRate]. */
    fun outFrames(inFrames: Int, srcRate: Int, dstRate: Int): Int =
        (inFrames.toLong() * dstRate / srcRate).toInt()

    /**
     * Decimates interleaved [x] ([channels] channels) from [srcRate] to [dstRate]. Returns [x] unchanged when
     * [dstRate] is not lower than [srcRate].
     */
    fun decimate(x: FloatArray, channels: Int, srcRate: Int, dstRate: Int): FloatArray {
        if (channels <= 0 || dstRate <= 0 || dstRate >= srcRate || x.isEmpty()) return x
        val inFrames = x.size / channels
        val ratio = srcRate.toDouble() / dstRate
        val half = ZEROS * ratio
        val tableSize = ceil(half * RES).toInt() + 2
        val table = FloatArray(tableSize)
        for (i in 0 until tableSize) {
            val t = i.toDouble() / RES
            val u = t / half
            val w = if (u >= 1.0) 0.0 else 0.42 + 0.5 * cos(PI * u) + 0.08 * cos(2 * PI * u)
            val a = PI * CUTOFF * t / ratio
            val sinc = if (i == 0) 1.0 else sin(a) / a
            table[i] = (CUTOFF / ratio * sinc * w).toFloat()
        }
        val outN = outFrames(inFrames, srcRate, dstRate)
        val out = FloatArray(outN * channels)
        for (o in 0 until outN) {
            val c = o * ratio
            val first = maxOf(0, ceil(c - half).toInt())
            val last = minOf(inFrames - 1, floor(c + half).toInt())
            for (ch in 0 until channels) {
                var acc = 0f
                for (n in first..last) {
                    val pos = abs(n - c) * RES
                    val idx = pos.toInt()
                    val frac = (pos - idx).toFloat()
                    val h = table[idx] + (table[idx + 1] - table[idx]) * frac
                    acc += x[n * channels + ch] * h
                }
                out[o * channels + ch] = acc
            }
        }
        return out
    }
}

/** What to do after the extractor's first seek landed at [landedUs] when the decoder wants to start at [targetUs]. */
enum class SeekAction { OK, RESEEK_EARLIER, SKIP_FORWARD, END }

object SeekPlan {
    /** Slack before the window start that is decoded to warm up the decoder (MP3 bit reservoir, AAC overlap). */
    const val PREROLL_US = 250_000L

    /** Landing further than this before the target means the container has no usable seek table. */
    const val FAR_BEFORE_US = 1_000_000L

    /** [landedUs] < 0 means the extractor is at the end of the stream. */
    fun decide(landedUs: Long, targetUs: Long, startUs: Long): SeekAction = when {
        landedUs < 0 -> SeekAction.END
        landedUs > startUs -> SeekAction.RESEEK_EARLIER
        targetUs - landedUs > FAR_BEFORE_US -> SeekAction.SKIP_FORWARD
        else -> SeekAction.OK
    }

    /** Where to aim the seek for a window starting at [startUs]. */
    fun target(startUs: Long): Long = maxOf(0L, startUs - PREROLL_US)

    /** Second attempt after overshooting. */
    fun earlierTarget(startUs: Long): Long = maxOf(0L, startUs - 4 * PREROLL_US)
}
