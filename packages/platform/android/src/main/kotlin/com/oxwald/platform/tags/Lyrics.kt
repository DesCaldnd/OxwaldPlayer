package com.oxwald.platform.tags

import java.nio.charset.Charset
import java.util.Locale

/** Lyrics text plus whether it is time-synced (LRC `[mm:ss.xx]` lines). */
data class LyricsResult(val text: String, val synced: Boolean)

object Lyrics {
    private val lrcLine = Regex("""^\s*\[\d{1,3}:\d{2}([.:]\d{1,3})?]""", RegexOption.MULTILINE)

    /** `TXXX` descriptions treated as lyrics (ffmpeg and some taggers write lyrics as a user text frame). */
    val userTextDescriptions = setOf("LYRICS", "UNSYNCEDLYRICS", "USLT")

    /**
     * Tag fields consulted per format, by priority. `SYLT` is the decoded ID3 synced frame (LRC); `TXXX` a user text
     * frame whose description is one of [userTextDescriptions].
     */
    fun fieldsFor(ext: String): List<String> = when (ext) {
        "mp3", "mp2" -> listOf("SYLT", "USLT", "TXXX")
        "wav", "aif", "aiff", "aifc", "dsf", "dff" -> listOf("USLT")
        "flac", "ogg", "oga", "opus" -> listOf("LYRICS", "UNSYNCEDLYRICS")
        "m4a", "m4b", "m4p", "mp4" -> listOf("©lyr")
        else -> listOf("LYRICS")
    }

    fun isSynced(text: String) = lrcLine.containsMatchIn(text)

    /**
     * Picks lyrics among [values] (field → text) in [fieldsFor] order: the first synced candidate wins, otherwise the
     * first non-blank one.
     */
    fun select(ext: String, values: Map<String, String?>): LyricsResult? {
        val candidates = fieldsFor(ext).mapNotNull { key -> values[key]?.trim()?.takeIf { it.isNotEmpty() } }
        val synced = candidates.firstOrNull { isSynced(it) }
        if (synced != null) return LyricsResult(synced, true)
        return candidates.firstOrNull()?.let { LyricsResult(it, false) }
    }

    /**
     * Decodes the synced part of an ID3v2 SYLT frame: `{text, terminator, u32 timestamp}*`. [encoding] is the ID3 text
     * encoding (0 ISO-8859-1, 1 UTF-16 with BOM, 2 UTF-16BE, 3 UTF-8). With [timestampFormat] 2 (ms) lines become LRC
     * `[mm:ss.xx]text`; with MPEG-frame timestamps (1) only the text is kept.
     */
    fun syltToLrc(encoding: Int, timestampFormat: Int, data: ByteArray): String? {
        val wide = encoding == 1 || encoding == 2
        val charset: Charset = when (encoding) {
            1 -> Charsets.UTF_16
            2 -> Charsets.UTF_16BE
            3 -> Charsets.UTF_8
            else -> Charsets.ISO_8859_1
        }
        val lines = ArrayList<String>()
        var p = 0
        while (p < data.size) {
            val end = terminator(data, p, wide)
            if (end < 0 || end + (if (wide) 2 else 1) + 4 > data.size) break
            var text = String(data, p, end - p, charset)
            text = text.removePrefix("\n").removePrefix("\r\n").trimEnd()
            val tsOff = end + if (wide) 2 else 1
            val ts = Mp4Parser.u32(data, tsOff)
            p = tsOff + 4
            lines += if (timestampFormat == 2) "${lrcTime(ts)}$text" else text
        }
        return lines.takeIf { it.isNotEmpty() }?.joinToString("\n")
    }

    private fun terminator(data: ByteArray, from: Int, wide: Boolean): Int {
        if (!wide) {
            for (i in from until data.size) if (data[i].toInt() == 0) return i
            return -1
        }
        var i = from
        while (i + 1 < data.size) {
            if (data[i].toInt() == 0 && data[i + 1].toInt() == 0) return i
            i += 2
        }
        return -1
    }

    /** `[mm:ss.xx]` for [ms]. */
    fun lrcTime(ms: Long): String {
        val minutes = ms / 60_000
        val seconds = (ms / 1000) % 60
        val hundredths = (ms % 1000) / 10
        return String.format(Locale.ROOT, "[%02d:%02d.%02d]", minutes, seconds, hundredths)
    }
}
