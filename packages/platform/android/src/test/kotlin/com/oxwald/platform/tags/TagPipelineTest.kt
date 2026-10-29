package com.oxwald.platform.tags

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.io.FileNotFoundException

/** Real files generated with ffmpeg (src/test/resources/tags), read through JAudioTagger and the MP4 probe. */
class TagPipelineTest {
    private fun fixture(name: String): String = File(javaClass.getResource("/tags/$name")!!.toURI()).path

    private val noFallback: (String) -> Pair<TrackTags, String?> = { error("fallback must not run") }
    private val failingFallback: (String) -> Pair<TrackTags, String?> = { throw IllegalStateException("no retriever") }

    @Test
    fun mp3WithId3Tags() {
        val t = TagPipeline.read(fixture("tagged.mp3"), noFallback)
        assertEquals(TagSource.JAUDIOTAGGER, t.source)
        assertEquals("Song Title", t.title)
        assertEquals("The Artist", t.artist)
        assertEquals("Various", t.albumArtist)
        assertEquals("The Album", t.album)
        assertEquals(2004, t.year)
        assertEquals("Rock", t.genre)
        assertEquals(3, t.trackNo)
        assertEquals(1, t.discNo)
        assertEquals("mp3", t.codec)
        assertEquals(22050, t.sampleRate)
        assertTrue("bitrate ${t.bitrate}", (t.bitrate ?: 0) > 0)
        assertTrue("duration ${t.durationMs}", t.durationMs in 1800L..2300L)
        assertTrue(t.hasEmbeddedCover)
        assertEquals("Plain words", t.lyrics)
        assertFalse(t.lyricsSynced)
        assertFalse(t.drmProtected)
    }

    @Test
    fun mp3WithSyltAndUslt() {
        val t = TagPipeline.read(fixture("synced.mp3"), noFallback)
        assertEquals("Synced", t.title)
        assertEquals("[00:01.50]First\n[01:02.34]Second", t.lyrics)
        assertTrue(t.lyricsSynced)
        assertFalse(t.hasEmbeddedCover)
    }

    @Test
    fun mp3Artwork() {
        val art = JaudiotaggerReader.artwork(File(fixture("tagged.mp3")))
        assertNotNull(art)
        // JPEG SOI marker
        assertArrayEquals(byteArrayOf(0xFF.toByte(), 0xD8.toByte()), art!!.copyOf(2))
        assertNull(JaudiotaggerReader.artwork(File(fixture("lyrics.flac"))))
        assertNull(JaudiotaggerReader.artwork(File(fixture("garbage.mp3"))))
    }

    @Test
    fun flacWithSyncedVorbisLyrics() {
        val t = TagPipeline.read(fixture("lyrics.flac"), noFallback)
        assertEquals("Flac Song", t.title)
        assertEquals("FA", t.artist)
        assertEquals(5, t.trackNo)
        assertEquals("flac", t.codec)
        assertEquals(44100, t.sampleRate)
        assertEquals("[00:01.00]Synced line", t.lyrics)
        assertTrue(t.lyricsSynced)
        assertFalse(t.hasEmbeddedCover)
    }

    @Test
    fun alacM4bWithQuickTimeChapters() {
        val t = TagPipeline.read(fixture("alac_chapters.m4b"), noFallback)
        assertEquals("alac", t.codec)
        assertEquals("Book", t.title)
        assertEquals("Narrator", t.artist)
        assertEquals(listOf("Chapter One", "Глава два"), t.chapters.map { it.title })
        assertEquals(0L, t.chapters[0].startMs)
        assertEquals(1000L, t.chapters[1].startMs)
        assertEquals(1000L, t.chapters[0].endMs)
        assertTrue("end ${t.chapters[1].endMs}", (t.chapters[1].endMs ?: 0) in 2900L..3100L)
        assertFalse(t.drmProtected)
    }

    @Test
    fun alacHighSampleRate() {
        val probe = TagPipeline.probeMp4(File(fixture("alac_96k.m4a")))!!
        assertEquals("alac", probe.codec)
        assertEquals(96000, probe.sampleRate)
        assertEquals("alac", TagPipeline.read(fixture("alac_96k.m4a"), noFallback).codec)
    }

    @Test
    fun plainAacM4a() {
        val t = TagPipeline.read(fixture("plain.m4a"), noFallback)
        assertEquals("aac", t.codec)
        assertTrue(t.chapters.isEmpty())
        assertEquals("", t.title)
    }

    @Test
    fun unparseableFileUsesFallbackThenPath() {
        val path = fixture("garbage.mp3")
        val viaFallback = TagPipeline.read(path) {
            TrackTags(title = "From MMR", source = TagSource.RETRIEVER) to "audio/mpeg"
        }
        assertEquals("From MMR", viaFallback.title)
        assertEquals(TagSource.RETRIEVER, viaFallback.source)
        assertEquals("mp3", viaFallback.codec)

        val viaPath = TagPipeline.read(path, failingFallback)
        assertEquals(TagSource.PATH, viaPath.source)
        assertEquals("garbage", viaPath.title)
    }

    @Test
    fun unsupportedExtensionSkipsJaudiotagger() {
        val dir = createTempDir()
        try {
            val ape = File(dir, "07 - Ape Song.ape").apply { writeBytes(ByteArray(64)) }
            val t = TagPipeline.read(ape.path, failingFallback)
            assertEquals("Ape Song", t.title)
            assertEquals(7, t.trackNo)
            assertEquals("ape", t.codec)
            val m4p = File(dir, "x.m4p").apply { writeBytes(ByteArray(16)) }
            assertTrue(TagPipeline.read(m4p.path, failingFallback).drmProtected)
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test(expected = FileNotFoundException::class)
    fun missingFileThrows() {
        TagPipeline.read("/definitely/not/here.mp3", noFallback)
    }

    @Test
    fun probeOfMissingFileIsNull() {
        assertNull(TagPipeline.probeMp4(File("/definitely/not/here.m4a")))
    }

    private fun createTempDir(): File = kotlin.io.path.createTempDirectory("oxw").toFile()
}
