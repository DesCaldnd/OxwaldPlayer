package com.oxwald.platform.tags

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TrackTagsTest {
    @Test
    fun wireFormat() {
        val wire = TrackTags(
            title = "T", artist = "A", albumArtist = "AA", album = "Al", year = 1999, genre = "Rock", trackNo = 2,
            discNo = 1, durationMs = 1000, bitrate = 320, sampleRate = 44100, codec = "mp3", hasEmbeddedCover = true,
            chapters = listOf(Chapter("c", 0, 10)), drmProtected = false, lyrics = "l", lyricsSynced = false,
            source = TagSource.JAUDIOTAGGER,
        ).toWire()
        assertEquals("T", wire["title"])
        assertEquals("AA", wire["albumArtist"])
        assertEquals(1999, wire["year"])
        assertEquals(320, wire["bitrate"])
        assertEquals(listOf(mapOf("title" to "c", "startMs" to 0L, "endMs" to 10L)), wire["chapters"])
        assertEquals("jaudiotagger", wire["source"])
        assertEquals(18, wire.size)
        assertEquals("path", TrackTags().toWire()["source"])
    }

    @Test
    fun finishMergesMp4Probe() {
        val probe = Mp4Info("alac", false, 5000, 96000, listOf(Chapter("x", 0, 5000)))
        val t = TrackTags(codec = null, durationMs = 0).finish("/a/b.m4a", "AAC", probe)
        assertEquals("alac", t.codec)
        assertEquals(5000L, t.durationMs)
        assertEquals(96000, t.sampleRate)
        assertEquals(1, t.chapters.size)
        assertFalse(t.drmProtected)
    }

    @Test
    fun finishKeepsTagReaderValuesAndAppliesDrmRules() {
        val t = TrackTags(durationMs = 42, sampleRate = 44100, codec = "aac").finish("/b.m4p", null, null)
        assertEquals(42L, t.durationMs)
        assertEquals(44100, t.sampleRate)
        assertEquals("aac", t.codec)
        assertTrue(t.drmProtected)
        val probe = Mp4Info(null, true, 0, null, emptyList())
        val drm = TrackTags(chapters = listOf(Chapter("keep", 0, null))).finish("/c.m4a", null, probe)
        assertTrue(drm.drmProtected)
        assertEquals("aac", drm.codec)
        assertEquals("keep", drm.chapters.single().title)
        assertEquals("ape", TrackTags().finish("/x.ape", "audio/x-ape", null).codec)
        val noAudio = Mp4Info(null, false, 0, null, emptyList(), audioTrackFound = false)
        assertTrue(TrackTags().finish("/d.m4p", null, noAudio).drmProtected)
        assertFalse(TrackTags().finish("/d.m4p", null, noAudio.copy(audioTrackFound = true)).drmProtected)
    }

    @Test
    fun numbersAndYears() {
        assertEquals(3, TagValues.parseNumber("03/12"))
        assertEquals(7, TagValues.parseNumber(" 7 of 9"))
        assertNull(TagValues.parseNumber("0"))
        assertNull(TagValues.parseNumber("x"))
        assertNull(TagValues.parseNumber(null))
        assertEquals(2001, TagValues.parseYear("2001-05-03"))
        assertEquals(1987, TagValues.parseYear("05/03/1987"))
        assertNull(TagValues.parseYear("12345"))
        assertNull(TagValues.parseYear(""))
        assertNull(TagValues.parseYear(null))
    }

    @Test
    fun cleaning() {
        assertEquals("a b", TagValues.clean(" a\u0000b "))
        assertEquals("", TagValues.clean(null))
        assertEquals("", TagValues.cleanArtist("<unknown>"))
        assertEquals("X", TagValues.cleanArtist("X"))
    }

    @Test
    fun genres() {
        assertEquals("Rock", TagValues.normalizeGenre("(17)"))
        assertEquals("Rock", TagValues.normalizeGenre("17"))
        assertEquals("Blues", TagValues.normalizeGenre("0"))
        assertEquals("Rock & Roll", TagValues.normalizeGenre("(78)"))
        assertEquals("Indie", TagValues.normalizeGenre("(17)Indie"))
        assertEquals("999", TagValues.normalizeGenre("999"))
        assertEquals("80s Pop", TagValues.normalizeGenre("80s Pop"))
        assertEquals("Jazz", TagValues.normalizeGenre("Jazz"))
        assertEquals("", TagValues.normalizeGenre(null))
    }

    @Test
    fun pathFallback() {
        val a = TagValues.fromPath("/Music/Album/03 - Song Name.ape")
        assertEquals("Song Name", a.title)
        assertEquals(3, a.trackNo)
        assertNull(a.discNo)
        assertEquals("ape", a.codec)
        assertEquals(TagSource.PATH, a.source)

        val b = TagValues.fromPath("/m/1-07 Track.wv")
        assertEquals(1, b.discNo)
        assertEquals(7, b.trackNo)
        assertEquals("Track", b.title)
        assertEquals("wavpack", b.codec)

        assertEquals(1, TagValues.fromPath("/m/01. Intro.dsf").trackNo)
        assertEquals("2001 Space Odyssey", TagValues.fromPath("/m/2001 Space Odyssey.mpc").title)
        assertNull(TagValues.fromPath("/m/2001 Space Odyssey.mpc").trackNo)
        assertEquals("noext", TagValues.fromPath("/m/noext").title)
        assertNull(TagValues.fromPath("/m/00 - Zero.mp3").trackNo)
    }

    @Test
    fun kbps() {
        assertEquals(320, TagValues.kbps(320_000))
        assertEquals(1, TagValues.kbps(700))
        assertNull(TagValues.kbps(0))
        assertNull(TagValues.kbps(null))
    }

    @Test
    fun coverSizing() {
        assertEquals(1, CoverSizing.sampleSize(600, 600, 512))
        assertEquals(2, CoverSizing.sampleSize(1200, 1400, 512))
        assertEquals(4, CoverSizing.sampleSize(3000, 2100, 512))
        assertEquals(1, CoverSizing.sampleSize(0, 10, 512))
        assertEquals(1, CoverSizing.sampleSize(4000, 100, 512))
        assertEquals(512 to 256, CoverSizing.targetSize(1000, 500, 512))
        assertEquals(256 to 512, CoverSizing.targetSize(600, 1200, 512))
        assertEquals(300 to 200, CoverSizing.targetSize(300, 200, 512))
        assertEquals(512 to 1, CoverSizing.targetSize(10_000, 1, 512))
    }

    @Test
    fun coverCacheName() {
        val a = CoverSizing.cacheName("/a.mp3", 10, 20, 512)
        assertTrue(a.matches(Regex("[0-9a-f]{40}\\.jpg")))
        assertEquals(a, CoverSizing.cacheName("/a.mp3", 10, 20, 512))
        assertFalse(a == CoverSizing.cacheName("/a.mp3", 10, 21, 512))
        assertFalse(a == CoverSizing.cacheName("/a.mp3", 10, 20, 256))
    }
}
