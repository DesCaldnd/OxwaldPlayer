package com.oxwald.platform.tags

import java.io.File
import java.io.RandomAccessFile
import java.util.Locale

/** ReplayGain values of one file: gains in dB (relative to the −18 LUFS reference), peaks as linear amplitude. */
data class ReplayGainTags(
    val trackGain: Double? = null,
    val albumGain: Double? = null,
    val trackPeak: Double? = null,
    val albumPeak: Double? = null,
) {
    val isEmpty: Boolean get() = trackGain == null && albumGain == null && trackPeak == null && albumPeak == null
}

/**
 * Pure ReplayGain tag parsing. The same logical keys live in ID3 `TXXX` frames (description), Vorbis comments, and MP4
 * freeform atoms (`----:com.apple.iTunes:replaygain_*`); callers hand over a case-insensitive key → raw value map. Opus
 * uses `R128_*_GAIN` instead: a signed Q7.8 number in dB relative to −23 LUFS, converted here to the ReplayGain
 * reference (−18 LUFS) by adding [R128_TO_RG_DB].
 */
object ReplayGain {
    const val TRACK_GAIN = "REPLAYGAIN_TRACK_GAIN"
    const val ALBUM_GAIN = "REPLAYGAIN_ALBUM_GAIN"
    const val TRACK_PEAK = "REPLAYGAIN_TRACK_PEAK"
    const val ALBUM_PEAK = "REPLAYGAIN_ALBUM_PEAK"
    const val R128_TRACK_GAIN = "R128_TRACK_GAIN"
    const val R128_ALBUM_GAIN = "R128_ALBUM_GAIN"

    /** Every key [select] consults. */
    val keys = listOf(TRACK_GAIN, ALBUM_GAIN, TRACK_PEAK, ALBUM_PEAK, R128_TRACK_GAIN, R128_ALBUM_GAIN)

    /** −18 LUFS (ReplayGain 2.0) is 5 LU louder than −23 LUFS (EBU R128). */
    const val R128_TO_RG_DB = 5.0

    private const val MAX_ABS_GAIN_DB = 100.0
    private val number = Regex("""[+-]?(?:\d+(?:[.,]\d*)?|[.,]\d+)""")

    /** "-6.50 dB", "+3.2dB", "−1,5 dB" (comma, Unicode minus) → dB; garbage → null. */
    fun parseGain(raw: String?): Double? {
        val v = parseNumber(raw) ?: return null
        return v.takeIf { kotlin.math.abs(it) <= MAX_ABS_GAIN_DB }
    }

    /** "0.988", "1.0" → linear peak; zero, negative and garbage → null. */
    fun parsePeak(raw: String?): Double? = parseNumber(raw)?.takeIf { it > 0 }

    /** Opus `R128_*_GAIN`: integer Q7.8 (1/256 dB, relative to −23 LUFS) → dB relative to −18 LUFS. */
    fun parseR128(raw: String?): Double? {
        val q = raw?.trim()?.toIntOrNull() ?: return null
        return (q / 256.0 + R128_TO_RG_DB).takeIf { kotlin.math.abs(it) <= MAX_ABS_GAIN_DB }
    }

    private fun parseNumber(raw: String?): Double? {
        val text = raw?.replace('−', '-')?.trim() ?: return null
        val m = number.find(text) ?: return null
        return m.value.replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() }
    }

    /** Picks the values out of [values] (keys matched case-insensitively); RG gain tags win over R128 ones. */
    fun select(values: Map<String, String?>): ReplayGainTags {
        val byKey = HashMap<String, String?>()
        for ((k, v) in values) byKey.putIfAbsent(k.trim().uppercase(Locale.ROOT), v)
        return ReplayGainTags(
            trackGain = parseGain(byKey[TRACK_GAIN]) ?: parseR128(byKey[R128_TRACK_GAIN]),
            albumGain = parseGain(byKey[ALBUM_GAIN]) ?: parseR128(byKey[R128_ALBUM_GAIN]),
            trackPeak = parsePeak(byKey[TRACK_PEAK]),
            albumPeak = parsePeak(byKey[ALBUM_PEAK]),
        )
    }

    /**
     * Vorbis comments (`NAME=value`) of an Ogg Opus `OpusTags` packet found in [head] (the first bytes of the file).
     * Tolerates truncation: returns the comments that were complete.
     */
    fun opusComments(head: ByteArray): Map<String, String> {
        val magic = "OpusTags".toByteArray(Charsets.US_ASCII)
        val start = indexOf(head, magic)
        if (start < 0) return emptyMap()
        var p = start + magic.size

        /** Little-endian u32 (Vorbis comment framing). */
        fun u32(): Int? {
            if (p + 4 > head.size) return null
            val v = (head[p].toLong() and 0xFF) or ((head[p + 1].toLong() and 0xFF) shl 8) or
                ((head[p + 2].toLong() and 0xFF) shl 16) or ((head[p + 3].toLong() and 0xFF) shl 24)
            p += 4
            return if (v <= Int.MAX_VALUE) v.toInt() else null
        }
        val vendor = u32() ?: return emptyMap()
        if (vendor > head.size) return emptyMap()
        p += vendor
        val count = u32() ?: return emptyMap()
        val out = LinkedHashMap<String, String>()
        for (i in 0 until count) {
            val len = u32() ?: break
            if (len > head.size - p) break
            val entry = String(head, p, len, Charsets.UTF_8)
            p += len
            val eq = entry.indexOf('=')
            if (eq > 0) out.putIfAbsent(entry.substring(0, eq).uppercase(Locale.ROOT), entry.substring(eq + 1))
        }
        return out
    }

    /** ReplayGain of an Ogg Opus [file] (JAudioTagger cannot read Opus); empty when it has no tags or is no Opus. */
    fun readOpus(file: File, headBytes: Int = 128 * 1024): ReplayGainTags = runCatching {
        val head = RandomAccessFile(file, "r").use { f ->
            val buf = ByteArray(minOf(f.length(), headBytes.toLong()).toInt())
            f.readFully(buf)
            buf
        }
        select(opusComments(head))
    }.getOrDefault(ReplayGainTags())

    private fun indexOf(data: ByteArray, pattern: ByteArray): Int {
        outer@ for (i in 0..data.size - pattern.size) {
            for (j in pattern.indices) if (data[i + j] != pattern[j]) continue@outer
            return i
        }
        return -1
    }
}
