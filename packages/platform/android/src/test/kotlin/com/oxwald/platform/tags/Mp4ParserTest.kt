package com.oxwald.platform.tags

import com.oxwald.platform.tags.Mp4Builder.audioEntry
import com.oxwald.platform.tags.Mp4Builder.box
import com.oxwald.platform.tags.Mp4Builder.cat
import com.oxwald.platform.tags.Mp4Builder.chapRef
import com.oxwald.platform.tags.Mp4Builder.chpl
import com.oxwald.platform.tags.Mp4Builder.fullBox
import com.oxwald.platform.tags.Mp4Builder.largeBox
import com.oxwald.platform.tags.Mp4Builder.mvhd
import com.oxwald.platform.tags.Mp4Builder.sinf
import com.oxwald.platform.tags.Mp4Builder.stsd
import com.oxwald.platform.tags.Mp4Builder.textSample
import com.oxwald.platform.tags.Mp4Builder.trak
import com.oxwald.platform.tags.Mp4Builder.u32
import com.oxwald.platform.tags.Mp4Builder.u64
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.io.RandomAccessFile

class Mp4ParserTest {
    private val ftyp = box("ftyp", "M4B ".toByteArray(), u32(0), "M4A mp42isom".toByteArray())

    private fun audioStbl(entry: ByteArray) = box("stbl", stsd(entry))

    private fun parse(bytes: ByteArray) = Mp4Parser(ByteArraySource(bytes)).parse()

    private fun movie(vararg kids: ByteArray) = cat(ftyp, box("moov", *kids))

    private fun sound(entry: ByteArray, vararg extra: ByteArray) = trak(1, "soun", 44100, audioStbl(entry), *extra)

    @Test
    fun aacTrackWithDurationAndSampleRate() {
        val info = parse(movie(mvhd(1000, 185_500), trak(1, "soun", 44100, audioStbl(audioEntry("mp4a", 44100)))))
        assertEquals("aac", info.codec)
        assertFalse(info.drmProtected)
        assertEquals(185_500L, info.durationMs)
        assertEquals(44100, info.sampleRate)
        assertTrue(info.chapters.isEmpty())
        assertTrue(info.audioTrackFound)
    }

    @Test
    fun detectsAlacInsideM4a() {
        // 96 kHz does not fit the 16.16 field (written as 0); the ALACSpecificConfig carries it at offset 20.
        val alacConfig = fullBox("alac", 0, ByteArray(20), u32(96000))
        val entry = audioEntry("alac", 0, alacConfig)
        val info = parse(movie(mvhd(44100, 44100 * 10), trak(1, "soun", 44100, audioStbl(entry))))
        assertEquals("alac", info.codec)
        assertEquals(96000, info.sampleRate)
        assertEquals(10_000L, info.durationMs)
    }

    @Test
    fun alacWithoutConfigUsesHeaderRate() {
        val info = parse(movie(trak(1, "soun", 44100, audioStbl(audioEntry("alac", 44100)))))
        assertEquals(44100, info.sampleRate)
        assertNull(parse(movie(trak(1, "soun", 0, audioStbl(audioEntry("alac", 0))))).sampleRate)
    }

    @Test
    fun otherSampleEntries() {
        val table = listOf("ac-3" to "ac3", "ec-3" to "eac3", "fLaC" to "flac", "Opus" to "opus", "zzzz" to null)
        for ((fourcc, codec) in table) {
            val info = parse(movie(mvhd(1000, 1), trak(1, "soun", 48000, audioStbl(audioEntry(fourcc, 48000)))))
            assertEquals(fourcc, codec, info.codec)
        }
    }

    @Test
    fun fairPlayDrmsEntryIsProtected() {
        val info = parse(movie(mvhd(600, 600), sound(audioEntry("drms", 44100, sinf("mp4a", "itun")))))
        assertTrue(info.drmProtected)
        assertEquals("aac", info.codec)
    }

    @Test
    fun encaWithSinfIsProtectedAndKeepsOriginalCodec() {
        val info = parse(movie(mvhd(600, 600), sound(audioEntry("enca", 44100, sinf("alac", "cenc")))))
        assertTrue(info.drmProtected)
        assertEquals("alac", info.codec)
    }

    @Test
    fun sinfInsidePlainEntryIsProtected() {
        val info = parse(movie(mvhd(600, 600), sound(audioEntry("mp4a", 44100, sinf("mp4a", "itun")))))
        assertTrue(info.drmProtected)
    }

    @Test
    fun ignoresNonAudioTracksForCodec() {
        val video = trak(1, "vide", 90000, box("stbl", stsd(box("avc1", ByteArray(78)))))
        val audio = trak(2, "soun", 44100, audioStbl(audioEntry("mp4a", 22050)))
        val info = parse(movie(mvhd(1000, 1), video, audio))
        assertEquals("aac", info.codec)
        assertEquals(22050, info.sampleRate)
    }

    @Test
    fun neroChplVersion1() {
        val chapters = listOf("Intro" to 0L, "Глава 1" to 600_000_000L, "End" to 1_200_000_000L)
        val info = parse(movie(mvhd(1000, 180_000), sound(audioEntry("mp4a", 44100)), box("udta", chpl(1, chapters))))
        assertEquals(
            listOf(
                Chapter("Intro", 0, 60_000),
                Chapter("Глава 1", 60_000, 120_000),
                Chapter("End", 120_000, 180_000),
            ),
            info.chapters,
        )
    }

    @Test
    fun neroChplVersion0AndUnknownDuration() {
        val info = parse(movie(box("udta", chpl(0, listOf("B" to 50_000_000L, "A" to 0L)))))
        assertEquals(listOf(Chapter("A", 0, 5_000), Chapter("B", 5_000, null)), info.chapters)
    }

    @Test
    fun truncatedChplKeepsCompleteEntries() {
        val full = chpl(1, listOf("One" to 0L, "Two" to 10_000_000L))
        val cut = full.copyOf(full.size - 2)
        // Fix the box size so the truncated box is still well-formed.
        val fixed = u32(cut.size.toLong()) + cut.copyOfRange(4, cut.size)
        val info = parse(movie(box("udta", fixed)))
        assertEquals(listOf(Chapter("One", 0, null)), info.chapters)
    }

    /** QuickTime chapter track: the audio trak references a text trak whose samples are the titles. */
    private fun quickTimeFile(utf16Second: Boolean = false, alsoChpl: Boolean = false): ByteArray {
        val samples =
            listOf(textSample("Prologue"), textSample("Часть 2", utf16 = utf16Second), textSample("Epilogue"))
        val mdatHeader = 8
        val dataStart = ftyp.size + mdatHeader
        val mdat = box("mdat", *samples.toTypedArray())
        // Two chunks: [s0, s1] at dataStart and [s2] after them.
        val chunk2 = dataStart + samples[0].size + samples[1].size
        val textStbl = box(
            "stbl",
            stsd(box("text", ByteArray(8))),
            fullBox("stts", 0, u32(2), u32(2), u32(30_000), u32(1), u32(45_000)), // timescale 1000 → 0, 30 s, 60 s
            fullBox("stsz", 0, u32(0), u32(3), *samples.map { u32(it.size.toLong()) }.toTypedArray()),
            fullBox("stsc", 0, u32(2), u32(1), u32(2), u32(1), u32(2), u32(1), u32(1)),
            fullBox("stco", 0, u32(2), u32(dataStart.toLong()), u32(chunk2.toLong())),
        )
        val audio = trak(1, "soun", 44100, audioStbl(audioEntry("mp4a", 44100)), chapRef(2))
        val text = trak(2, "text", 1000, textStbl)
        val udta = if (alsoChpl) arrayOf(box("udta", chpl(1, listOf("Nero" to 0L)))) else emptyArray()
        return cat(ftyp, mdat, box("moov", mvhd(1000, 100_000), audio, text, *udta))
    }

    @Test
    fun quickTimeChapterTrack() {
        assertEquals(
            listOf(
                Chapter("Prologue", 0, 30_000),
                Chapter("Часть 2", 30_000, 60_000),
                Chapter("Epilogue", 60_000, 100_000),
            ),
            parse(quickTimeFile()).chapters,
        )
    }

    @Test
    fun quickTimeUtf16TitlesAndPreferenceOverChpl() {
        val chapters = parse(quickTimeFile(utf16Second = true, alsoChpl = true)).chapters
        assertEquals(listOf("Prologue", "Часть 2", "Epilogue"), chapters.map { it.title })
    }

    @Test
    fun quickTimeTrackWithCo64AndFixedSampleSize() {
        val sample = textSample("Same")
        val dataStart = ftyp.size + 8
        val mdat = box("mdat", sample, sample)
        val stbl = box(
            "stbl",
            fullBox("stts", 0, u32(1), u32(2), u32(5)),
            fullBox("stsz", 0, u32(sample.size.toLong()), u32(2)),
            fullBox("stsc", 0, u32(1), u32(1), u32(2), u32(1)),
            fullBox("co64", 0, u32(1), u64(dataStart.toLong())),
        )
        val moov = box("moov", sound(audioEntry("mp4a", 8000), chapRef(9, 2)), trak(2, "text", 10, stbl))
        val file = cat(ftyp, mdat, moov)
        assertEquals(listOf(Chapter("Same", 0, 500), Chapter("Same", 500, null)), parse(file).chapters)
    }

    @Test
    fun chapterTrackMissingTablesFallsBackToChpl() {
        val stbl = box("stbl", fullBox("stts", 0, u32(0)))
        val file = movie(
            trak(1, "soun", 8000, audioStbl(audioEntry("mp4a", 8000)), chapRef(2)),
            trak(2, "text", 1000, stbl),
            box("udta", chpl(1, listOf("Only" to 0L))),
        )
        assertEquals(listOf(Chapter("Only", 0, null)), parse(file).chapters)
    }

    @Test
    fun version1HeadersAndLargeBoxes() {
        val trakV1 = box(
            "trak",
            Mp4Builder.tkhd(1, version = 1),
            box(
                "mdia",
                Mp4Builder.mdhd(48000, 0, version = 1),
                Mp4Builder.hdlr("soun"),
                box("minf", audioStbl(audioEntry("mp4a", 48000))),
            ),
        )
        val bytes = cat(ftyp, largeBox("moov", mvhd(1000, 5_000_000_000L, version = 1), trakV1))
        val info = parse(bytes)
        assertEquals(5_000_000_000L, info.durationMs)
        assertEquals("aac", info.codec)
    }

    @Test
    fun sizeZeroBoxRunsToEnd() {
        val moov = box("moov", mvhd(1000, 42))
        val open = u32(0) + moov.copyOfRange(4, moov.size)
        assertEquals(42L, parse(cat(ftyp, open)).durationMs)
    }

    @Test
    fun garbageAndEmptyInput() {
        assertNull(parse(ByteArray(0)).codec)
        assertFalse(parse(ByteArray(0)).audioTrackFound)
        assertFalse(parse(movie(mvhd(1000, 1))).audioTrackFound)
        assertNull(parse("not an mp4 file at all".toByteArray()).codec)
        val bogusSize = u32(4) + "moov".toByteArray()
        assertFalse(parse(bogusSize).drmProtected)
        // moov size larger than the file
        assertTrue(parse(u32(1000) + "moov".toByteArray() + ByteArray(10)).chapters.isEmpty())
        // mvhd too short, unknown duration marker
        assertEquals(0L, parse(movie(fullBox("mvhd", 0, u32(0)))).durationMs)
        assertEquals(0L, parse(movie(mvhd(1000, 0xFFFFFFFFL))).durationMs)
        assertEquals(0L, parse(movie(mvhd(0, 10))).durationMs)
    }

    @Test
    fun sampleOffsetsAcrossStscRuns() {
        val offsets = Mp4Parser.sampleOffsets(
            chunkOffsets = listOf(100, 200, 300),
            stsc = listOf(1L to 2L, 3L to 1L),
            sizes = listOf(10, 20, 30, 40, 50),
        )
        assertEquals(listOf(100L, 110L, 200L, 230L, 300L), offsets)
        assertTrue(Mp4Parser.sampleOffsets(listOf(1), emptyList(), listOf(5)).isEmpty())
    }

    @Test
    fun decodeTextVariants() {
        val le = byteArrayOf(0xFF.toByte(), 0xFE.toByte()) + "Hi".toByteArray(Charsets.UTF_16LE)
        assertEquals("Hi", Mp4Parser.decodeText(le, 0, le.size))
        assertEquals("", Mp4Parser.decodeText(ByteArray(0), 0, 0))
        assertEquals("ok", Mp4Parser.decodeText("ok\u0000".toByteArray(), 0, 3))
    }

    @Test
    fun withEndsSortsAndCloses() {
        assertEquals(
            listOf(Chapter("a", 0, 10), Chapter("b", 10, null)),
            Mp4Parser.withEnds(listOf("b" to 10L, "a" to 0L), durationMs = 5),
        )
        assertTrue(Mp4Parser.withEnds(emptyList(), 100).isEmpty())
    }

    @Test
    fun byteArraySourceBounds() {
        val src = ByteArraySource(byteArrayOf(1, 2, 3))
        val buf = ByteArray(4)
        assertEquals(2, src.read(1, buf, 0, 4))
        assertEquals(0, src.read(3, buf, 0, 1))
        assertEquals(0, src.read(-1, buf, 0, 1))
    }

    @Test
    fun fileByteSourceReadsFromDisk() {
        val f = File.createTempFile("oxw", ".m4b")
        try {
            f.writeBytes(quickTimeFile())
            val info = RandomAccessFile(f, "r").use { Mp4Parser(FileByteSource(it)).parse() }
            assertEquals(3, info.chapters.size)
            val buf = ByteArray(8)
            RandomAccessFile(f, "r").use { assertEquals(0, FileByteSource(it).read(f.length(), buf, 0, 8)) }
        } finally {
            f.delete()
        }
    }

    @Test
    fun codecTable() {
        assertEquals("mp3", Mp4Codecs.forSampleEntry(".mp3"))
        assertEquals("dts", Mp4Codecs.forSampleEntry("dtsc"))
        assertEquals("amr", Mp4Codecs.forSampleEntry("samr"))
        assertEquals("aac", Mp4Codecs.forSampleEntry("drms"))
        assertNull(Mp4Codecs.forSampleEntry("drmi"))
    }

    @Test
    fun chapterWire() {
        assertEquals(mapOf("title" to "x", "startMs" to 1L, "endMs" to null), Chapter("x", 1, null).toWire())
    }
}
