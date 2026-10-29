package com.oxwald.platform.tags

import java.io.RandomAccessFile
import java.nio.charset.Charset

/** Random read access to a file (or a byte array in tests). */
interface ByteSource {
    val size: Long

    /** Reads up to [length] bytes at [position]; returns the number read (less at end of data). */
    fun read(position: Long, buffer: ByteArray, offset: Int, length: Int): Int
}

class ByteArraySource(private val bytes: ByteArray) : ByteSource {
    override val size: Long get() = bytes.size.toLong()

    override fun read(position: Long, buffer: ByteArray, offset: Int, length: Int): Int {
        if (position < 0 || position >= bytes.size) return 0
        val n = minOf(length.toLong(), bytes.size - position).toInt()
        System.arraycopy(bytes, position.toInt(), buffer, offset, n)
        return n
    }
}

class FileByteSource(private val file: RandomAccessFile) : ByteSource {
    override val size: Long = file.length()

    override fun read(position: Long, buffer: ByteArray, offset: Int, length: Int): Int {
        file.seek(position)
        var total = 0
        while (total < length) {
            val n = file.read(buffer, offset + total, length - total)
            if (n <= 0) break
            total += n
        }
        return total
    }
}

/** A chapter start/end in ms; [endMs] is null when unknown (last chapter of a file without a duration). */
data class Chapter(val title: String, val startMs: Long, val endMs: Long?) {
    fun toWire(): Map<String, Any?> = mapOf("title" to title, "startMs" to startMs, "endMs" to endMs)
}

/** What [Mp4Parser] learns about an MP4/M4A/M4B/M4P file. */
data class Mp4Info(
    /** Lower-case codec of the first audio track (`aac`, `alac`, `ac3`, `eac3`, `flac`, `opus`, `mp3`), or null. */
    val codec: String?,
    /** Audio sample entry is `drms`/`drmi`/`enca` or carries a `sinf` (protection scheme info) box. */
    val drmProtected: Boolean,
    /** Movie duration (mvhd), 0 when unknown. */
    val durationMs: Long,
    val sampleRate: Int?,
    val chapters: List<Chapter>,
    /** False when no audio sample entry was found (not an MP4, or damaged): [drmProtected] then means nothing. */
    val audioTrackFound: Boolean = true,
)

/**
 * Minimal ISO-BMFF box walker. JAudioTagger reads neither Nero (`moov/udta/chpl`) nor QuickTime chapter tracks
 * (a `text` track referenced by `tref/chap` from the audio track), so they are parsed here.
 *
 * Chapters: the QuickTime track wins when it yields any chapter (iTunes/Audible/ffmpeg write it; ffmpeg writes both),
 * otherwise `chpl`. Everything is bounds-checked; malformed input yields fewer results, never an exception other
 * than an I/O error from the [ByteSource].
 */
class Mp4Parser(private val src: ByteSource) {
    class Box(val type: String, val start: Long, val headerSize: Int, val size: Long) {
        val dataStart: Long get() = start + headerSize
        val end: Long get() = start + size
        val dataSize: Long get() = size - headerSize
    }

    private class TrackInfo(
        val trackId: Long,
        val handler: String?,
        val timescale: Long,
        val stbl: Box?,
        val chapterRefs: List<Long>,
    )

    fun parse(): Mp4Info {
        val moov = children(0, src.size).firstOrNull { it.type == "moov" }
            ?: return Mp4Info(null, false, 0, null, emptyList(), audioTrackFound = false)
        val moovKids = children(moov.dataStart, moov.end)
        val durationMs = moovKids.firstOrNull { it.type == "mvhd" }?.let { readMediaHeaderDurationMs(it) } ?: 0L
        val tracks = moovKids.filter { it.type == "trak" }.map { readTrack(it) }
        val audio = tracks.firstOrNull { it.handler == "soun" }

        var codec: String? = null
        var drm = false
        var sampleRate: Int? = null
        var found = false
        audio?.stbl?.let { stbl ->
            val entry = firstSampleEntry(stbl)
            if (entry != null) {
                found = true
                codec = codecForSampleEntry(entry)
                drm = isProtectedSampleEntry(entry)
                sampleRate = audioSampleRate(entry)
            }
        }

        val qtChapters = audio?.chapterRefs.orEmpty()
            .asSequence()
            .mapNotNull { ref -> tracks.firstOrNull { it.trackId == ref && it.handler == "text" } }
            .map { readTextTrackChapters(it) }
            .firstOrNull { it.isNotEmpty() }
            .orEmpty()
        val starts = qtChapters.ifEmpty {
            moovKids.firstOrNull { it.type == "udta" }
                ?.let { udta -> children(udta.dataStart, udta.end).firstOrNull { it.type == "chpl" } }
                ?.let { readChpl(it) }
                .orEmpty()
        }
        return Mp4Info(codec, drm, durationMs, sampleRate, withEnds(starts, durationMs), found)
    }

    /** Boxes laid out back to back in [from, to). Stops at the first malformed header. */
    fun children(from: Long, to: Long): List<Box> {
        val out = ArrayList<Box>()
        var pos = from
        val header = ByteArray(16)
        while (pos + 8 <= to && out.size < MAX_CHILDREN) {
            if (src.read(pos, header, 0, 8) < 8) break
            var size = u32(header, 0)
            val type = String(header, 4, 4, Charsets.ISO_8859_1)
            var headerSize = 8
            if (size == 1L) {
                if (src.read(pos + 8, header, 8, 8) < 8) break
                size = u64(header, 8)
                headerSize = 16
            } else if (size == 0L) {
                size = to - pos
            }
            if (size < headerSize || pos + size > to) break
            out += Box(type, pos, headerSize, size)
            pos += size
        }
        return out
    }

    private fun child(parent: Box?, type: String): Box? =
        parent?.let { p -> children(p.dataStart, p.end).firstOrNull { it.type == type } }

    private fun readTrack(trak: Box): TrackInfo {
        val kids = children(trak.dataStart, trak.end)
        val tkhd = kids.firstOrNull { it.type == "tkhd" }
        val trackId = tkhd?.let {
            val b = bytes(it.dataStart, 24)
            if (b.size < 24) null else if (b[0].toInt() == 1) u32(b, 20) else u32(b, 12)
        } ?: -1L
        val mdia = kids.firstOrNull { it.type == "mdia" }
        val mdiaKids = mdia?.let { children(it.dataStart, it.end) }.orEmpty()
        val handler = mdiaKids.firstOrNull { it.type == "hdlr" }?.let {
            val b = bytes(it.dataStart, 12)
            if (b.size < 12) null else String(b, 8, 4, Charsets.ISO_8859_1)
        }
        val timescale = mdiaKids.firstOrNull { it.type == "mdhd" }?.let { readTimescale(it) } ?: 0L
        val stbl = child(mdiaKids.firstOrNull { it.type == "minf" }, "stbl")
        val chap = child(kids.firstOrNull { it.type == "tref" }, "chap")
        val refs = chap?.let { box ->
            val b = bytes(box.dataStart, minOf(box.dataSize, 4L * MAX_REFS).toInt())
            (0 until b.size / 4).map { u32(b, it * 4) }
        }.orEmpty()
        return TrackInfo(trackId, handler, timescale, stbl, refs)
    }

    /** mvhd/mdhd: version, flags, times, timescale, duration. */
    private fun readTimescaleAndDuration(box: Box): Pair<Long, Long>? {
        val b = bytes(box.dataStart, 32)
        if (b.isEmpty()) return null
        return if (b[0].toInt() == 1) {
            if (b.size < 32) null else u32(b, 20) to u64(b, 24)
        } else {
            if (b.size < 20) null else u32(b, 12) to u32(b, 16)
        }
    }

    private fun readTimescale(box: Box): Long? = readTimescaleAndDuration(box)?.first

    private fun readMediaHeaderDurationMs(box: Box): Long? {
        val (timescale, duration) = readTimescaleAndDuration(box) ?: return null
        if (timescale <= 0 || duration < 0 || duration == 0xFFFFFFFFL) return null
        return duration * 1000 / timescale
    }

    private fun firstSampleEntry(stbl: Box): Box? {
        val stsd = child(stbl, "stsd") ?: return null
        // FullBox (4) + entry_count (4), then sample entries.
        return children(stsd.dataStart + 8, stsd.end).firstOrNull()
    }

    private fun audioSampleRate(entry: Box): Int? {
        if (entry.type == "alac") alacConfigSampleRate(entry)?.let { return it }
        // SampleEntry(8) + version/revision/vendor(8) + channels(2) + bits(2) + compression(2) + packet(2) + rate 16.16.
        val b = bytes(entry.dataStart + 24, 4)
        if (b.size < 4) return null
        val rate = (u32(b, 0) ushr 16).toInt()
        return if (rate > 0) rate else null
    }

    /** Rates above 65535 Hz do not fit the 16.16 field; ALACSpecificConfig (in the `alac` child) has the real one. */
    private fun alacConfigSampleRate(entry: Box): Int? {
        val config = sampleEntryChildren(entry).firstOrNull { it.type == "alac" } ?: return null
        val b = bytes(config.dataStart + 4 + 20, 4)
        if (b.size < 4) return null
        return u32(b, 0).toInt().takeIf { it > 0 }
    }

    private fun sampleEntryChildren(entry: Box): List<Box> {
        val head = bytes(entry.dataStart + 8, 2)
        val version = if (head.size == 2) ((head[0].toInt() and 0xFF) shl 8) or (head[1].toInt() and 0xFF) else 0
        val skip = when (version) {
            1 -> 28L + 16
            2 -> 28L + 36
            else -> 28L
        }
        return children(entry.dataStart + skip, entry.end)
    }

    private fun codecForSampleEntry(entry: Box): String? {
        val type = if (entry.type == "enca" || entry.type == "drms" || entry.type == "drmi") {
            originalFormat(entry) ?: entry.type
        } else {
            entry.type
        }
        return Mp4Codecs.forSampleEntry(type)
    }

    /** `sinf/frma` holds the original sample entry type of an encrypted entry. */
    private fun originalFormat(entry: Box): String? {
        val sinf = sampleEntryChildren(entry).firstOrNull { it.type == "sinf" } ?: return null
        val frma = child(sinf, "frma") ?: return null
        val b = bytes(frma.dataStart, 4)
        return if (b.size == 4) String(b, Charsets.ISO_8859_1) else null
    }

    private fun isProtectedSampleEntry(entry: Box): Boolean =
        entry.type in PROTECTED_ENTRIES || sampleEntryChildren(entry).any { it.type == "sinf" }

    /** Nero chapters: FullBox, [reserved u32 if version>0], count u8, {start u64 (100 ns), len u8, title}. */
    private fun readChpl(box: Box): List<Pair<String, Long>> {
        val data = bytes(box.dataStart, minOf(box.dataSize, MAX_BOX_READ.toLong()).toInt())
        if (data.size < 5) return emptyList()
        var p = if (data[0].toInt() != 0) 8 else 4
        if (p >= data.size) return emptyList()
        val count = data[p].toInt() and 0xFF
        p += 1
        val out = ArrayList<Pair<String, Long>>(count)
        repeat(count) {
            if (p + 9 > data.size) return out
            val start = u64(data, p) / 10_000
            val len = data[p + 8].toInt() and 0xFF
            p += 9
            if (p + len > data.size) return out
            out += String(data, p, len, Charsets.UTF_8) to start
            p += len
        }
        return out
    }

    /** Reads the text samples of a QuickTime chapter track: each is u16 length + text (UTF-8, or UTF-16 with BOM). */
    private fun readTextTrackChapters(track: TrackInfo): List<Pair<String, Long>> {
        val stbl = track.stbl ?: return emptyList()
        if (track.timescale <= 0) return emptyList()
        val kids = children(stbl.dataStart, stbl.end)
        val durations = kids.firstOrNull { it.type == "stts" }?.let { readStts(it) } ?: return emptyList()
        val sizes = kids.firstOrNull { it.type == "stsz" }?.let { readStsz(it) } ?: return emptyList()
        val chunkOffsets = (kids.firstOrNull { it.type == "stco" } ?: kids.firstOrNull { it.type == "co64" })
            ?.let { readChunkOffsets(it) } ?: return emptyList()
        val stsc = kids.firstOrNull { it.type == "stsc" }?.let { readStsc(it) } ?: return emptyList()
        val offsets = sampleOffsets(chunkOffsets, stsc, sizes)
        val count = minOf(offsets.size, sizes.size)
        val out = ArrayList<Pair<String, Long>>(count)
        var time = 0L
        for (i in 0 until count) {
            val title = readTextSample(offsets[i], sizes[i])
            out += title to time * 1000 / track.timescale
            time += durations.getOrElse(i) { 0L }
        }
        return out
    }

    private fun readTextSample(offset: Long, size: Int): String {
        if (size < 2) return ""
        val b = bytes(offset, minOf(size, MAX_TITLE_BYTES + 2))
        if (b.size < 2) return ""
        val len = minOf(((b[0].toInt() and 0xFF) shl 8) or (b[1].toInt() and 0xFF), b.size - 2)
        return decodeText(b, 2, len)
    }

    private fun readStts(box: Box): List<Long>? {
        val head = bytes(box.dataStart, 8)
        if (head.size < 8) return null
        val entries = minOf(u32(head, 4), MAX_SAMPLES.toLong()).toInt()
        val b = bytes(box.dataStart + 8, entries * 8)
        val out = ArrayList<Long>()
        for (i in 0 until b.size / 8) {
            val n = u32(b, i * 8)
            val delta = u32(b, i * 8 + 4)
            for (k in 0 until minOf(n, (MAX_SAMPLES - out.size).toLong())) out += delta
            if (out.size >= MAX_SAMPLES) break
        }
        return out
    }

    private fun readStsz(box: Box): List<Int>? {
        val head = bytes(box.dataStart, 12)
        if (head.size < 12) return null
        val fixed = u32(head, 4)
        val count = minOf(u32(head, 8), MAX_SAMPLES.toLong()).toInt()
        if (fixed != 0L) return List(count) { fixed.toInt() }
        val b = bytes(box.dataStart + 12, count * 4)
        return (0 until b.size / 4).map { u32(b, it * 4).toInt() }
    }

    private fun readChunkOffsets(box: Box): List<Long>? {
        val head = bytes(box.dataStart, 8)
        if (head.size < 8) return null
        val width = if (box.type == "co64") 8 else 4
        val count = minOf(u32(head, 4), MAX_SAMPLES.toLong()).toInt()
        val b = bytes(box.dataStart + 8, count * width)
        return (0 until b.size / width).map { if (width == 8) u64(b, it * 8) else u32(b, it * 4) }
    }

    /** (first_chunk, samples_per_chunk) pairs. */
    private fun readStsc(box: Box): List<Pair<Long, Long>>? {
        val head = bytes(box.dataStart, 8)
        if (head.size < 8) return null
        val count = minOf(u32(head, 4), MAX_SAMPLES.toLong()).toInt()
        val b = bytes(box.dataStart + 8, count * 12)
        return (0 until b.size / 12).map { u32(b, it * 12) to u32(b, it * 12 + 4) }
    }

    private fun bytes(position: Long, length: Int): ByteArray {
        if (length <= 0 || position < 0 || position >= src.size) return ByteArray(0)
        val n = minOf(length.toLong(), src.size - position).toInt()
        val buf = ByteArray(n)
        val read = src.read(position, buf, 0, n)
        return if (read == n) buf else buf.copyOf(maxOf(read, 0))
    }

    companion object {
        private const val MAX_CHILDREN = 4096
        private const val MAX_REFS = 64
        private const val MAX_SAMPLES = 10_000
        private const val MAX_BOX_READ = 1 shl 20
        private const val MAX_TITLE_BYTES = 1024
        private val PROTECTED_ENTRIES = setOf("drms", "drmi", "enca")

        fun u32(b: ByteArray, off: Int): Long =
            ((b[off].toLong() and 0xFF) shl 24) or ((b[off + 1].toLong() and 0xFF) shl 16) or
                ((b[off + 2].toLong() and 0xFF) shl 8) or (b[off + 3].toLong() and 0xFF)

        fun u64(b: ByteArray, off: Int): Long = (u32(b, off) shl 32) or u32(b, off + 4)

        /** Absolute file offset of every sample, given chunk offsets, stsc runs and sample sizes. */
        fun sampleOffsets(chunkOffsets: List<Long>, stsc: List<Pair<Long, Long>>, sizes: List<Int>): List<Long> {
            val out = ArrayList<Long>(sizes.size)
            var sample = 0
            for ((chunkIndex, chunkStart) in chunkOffsets.withIndex()) {
                val chunkNo = chunkIndex + 1L
                val perChunk = stsc.lastOrNull { it.first <= chunkNo }?.second ?: 0L
                var offset = chunkStart
                var k = 0L
                while (k < perChunk && sample < sizes.size) {
                    out += offset
                    offset += sizes[sample]
                    sample++
                    k++
                }
                if (sample >= sizes.size) break
            }
            return out
        }

        fun decodeText(b: ByteArray, off: Int, len: Int): String {
            if (len <= 0) return ""
            val charset: Charset
            var start = off
            var n = len
            if (len >= 2 && b[off] == 0xFE.toByte() && b[off + 1] == 0xFF.toByte()) {
                charset = Charsets.UTF_16BE; start += 2; n -= 2
            } else if (len >= 2 && b[off] == 0xFF.toByte() && b[off + 1] == 0xFE.toByte()) {
                charset = Charsets.UTF_16LE; start += 2; n -= 2
            } else {
                charset = Charsets.UTF_8
            }
            return String(b, start, n, charset).trimEnd('\u0000').trim()
        }

        /** Adds end times: the next chapter's start, or [durationMs] for the last one (null when unknown). */
        fun withEnds(starts: List<Pair<String, Long>>, durationMs: Long): List<Chapter> {
            val sorted = starts.sortedBy { it.second }
            return sorted.mapIndexed { i, (title, start) ->
                val end = if (i + 1 < sorted.size) sorted[i + 1].second else durationMs.takeIf { it > start }
                Chapter(title, start, end)
            }
        }
    }
}

/** MP4 sample entry fourcc → codec name used by the library (`AudioFormats.ffmpegCodecs`). */
object Mp4Codecs {
    fun forSampleEntry(type: String): String? = when (type) {
        "mp4a", "drms" -> "aac"
        "alac" -> "alac"
        "ac-3" -> "ac3"
        "ec-3" -> "eac3"
        "fLaC" -> "flac"
        "Opus" -> "opus"
        ".mp3" -> "mp3"
        "dtsc", "dtsh", "dtsl", "dtse" -> "dts"
        "samr" -> "amr"
        else -> null
    }
}
