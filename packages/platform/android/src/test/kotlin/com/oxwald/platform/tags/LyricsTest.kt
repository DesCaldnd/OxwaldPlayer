package com.oxwald.platform.tags

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LyricsTest {
    @Test
    fun fieldsPerFormat() {
        assertEquals(listOf("SYLT", "USLT", "TXXX"), Lyrics.fieldsFor("mp3"))
        assertEquals(listOf("USLT"), Lyrics.fieldsFor("wav"))
        assertEquals(listOf("LYRICS", "UNSYNCEDLYRICS"), Lyrics.fieldsFor("flac"))
        assertEquals(listOf("LYRICS", "UNSYNCEDLYRICS"), Lyrics.fieldsFor("ogg"))
        assertEquals(listOf("©lyr"), Lyrics.fieldsFor("m4a"))
        assertEquals(listOf("LYRICS"), Lyrics.fieldsFor("wma"))
    }

    @Test
    fun syncedWinsOverPlain() {
        val r = Lyrics.select("mp3", mapOf("SYLT" to "[00:01.00]a", "USLT" to "plain"))
        assertEquals(LyricsResult("[00:01.00]a", true), r)
    }

    @Test
    fun plainUsedWhenNoSynced() {
        assertEquals(LyricsResult("plain", false), Lyrics.select("mp3", mapOf("SYLT" to null, "USLT" to " plain ")))
    }

    @Test
    fun lrcInsideUnsyncedFieldCountsAsSynced() {
        val r = Lyrics.select("flac", mapOf("LYRICS" to "words", "UNSYNCEDLYRICS" to "[01:02.5]la\n[01:03]la"))
        assertEquals(true, r?.synced)
        assertEquals("[01:02.5]la\n[01:03]la", r?.text)
    }

    @Test
    fun firstNonBlankInOrder() {
        assertEquals("u", Lyrics.select("flac", mapOf("LYRICS" to "  ", "UNSYNCEDLYRICS" to "u"))?.text)
        assertEquals("m", Lyrics.select("m4b", mapOf("©lyr" to "m", "LYRICS" to "ignored"))?.text)
        assertNull(Lyrics.select("flac", emptyMap()))
        assertNull(Lyrics.select("mp3", mapOf("LYRICS" to "wrong field")))
    }

    @Test
    fun isSynced() {
        assertTrue(Lyrics.isSynced("intro\n[00:12.34]x"))
        assertTrue(Lyrics.isSynced("[1:02]x"))
        assertFalse(Lyrics.isSynced("[Chorus]\nla la"))
    }

    @Test
    fun syltLatin1Milliseconds() {
        val data = "Hello".toByteArray(Charsets.ISO_8859_1) + 0 + Mp4Builder.u32(1500) +
            "\nWorld".toByteArray(Charsets.ISO_8859_1) + 0 + Mp4Builder.u32(62_340)
        assertEquals("[00:01.50]Hello\n[01:02.34]World", Lyrics.syltToLrc(0, 2, data))
    }

    @Test
    fun syltUtf8AndMpegFrames() {
        val data = "Привет".toByteArray(Charsets.UTF_8) + 0 + Mp4Builder.u32(10)
        assertEquals("Привет", Lyrics.syltToLrc(3, 1, data))
    }

    @Test
    fun syltUtf16() {
        val be = "Hi".toByteArray(Charsets.UTF_16BE) + byteArrayOf(0, 0) + Mp4Builder.u32(0)
        assertEquals("[00:00.00]Hi", Lyrics.syltToLrc(2, 2, be))
        val bom = byteArrayOf(0xFF.toByte(), 0xFE.toByte()) + "Yo".toByteArray(Charsets.UTF_16LE) +
            byteArrayOf(0, 0) + Mp4Builder.u32(1000)
        assertEquals("[00:01.00]Yo", Lyrics.syltToLrc(1, 2, bom))
    }

    @Test
    fun syltTruncatedOrEmpty() {
        assertNull(Lyrics.syltToLrc(0, 2, ByteArray(0)))
        assertNull(Lyrics.syltToLrc(0, 2, "no terminator".toByteArray()))
        assertNull(Lyrics.syltToLrc(0, 2, "x".toByteArray() + 0 + byteArrayOf(0, 0)))
        assertNull(Lyrics.syltToLrc(2, 2, byteArrayOf(0, 65, 0)))
    }

    @Test
    fun lrcTimeFormat() {
        assertEquals("[00:00.00]", Lyrics.lrcTime(0))
        assertEquals("[10:05.99]", Lyrics.lrcTime(605_999))
        assertEquals("[123:00.00]", Lyrics.lrcTime(123 * 60_000L))
    }
}
