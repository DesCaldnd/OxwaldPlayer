package com.oxwald.platform.tags

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FormatDetectionTest {
    @Test
    fun extensions() {
        assertEquals("flac", FormatDetection.extensionOf("/a/b/Song.FLAC"))
        assertEquals("", FormatDetection.extensionOf("/a.dir/noext"))
        assertEquals("", FormatDetection.extensionOf("/a/.hidden"))
        assertEquals("", FormatDetection.extensionOf("/a/trailing."))
        assertTrue(FormatDetection.isMp4Container("/x/book.m4b"))
        assertFalse(FormatDetection.isMp4Container("/x/a.aac"))
        assertTrue(FormatDetection.isJaudiotaggerFormat("/x/a.dsf"))
        assertFalse(FormatDetection.isJaudiotaggerFormat("/x/a.ape"))
        assertFalse(FormatDetection.isJaudiotaggerFormat("/x/a.opus"))
    }

    @Test
    fun jaudiotaggerEncodingStrings() {
        val cases = mapOf(
            "ALAC" to "alac",
            "Apple Lossless" to "alac",
            "AAC" to "aac",
            "FLAC 16 bits" to "flac",
            "Ogg Vorbis v1" to "vorbis",
            "Opus" to "opus",
            "MPEG-1 Layer 3" to "mp3",
            "mp3" to "mp3",
            "MPEG-1 Layer 2" to "mp2",
            "ASF (audio): 0x0161 (Windows Media Audio (ver 7,8,9))" to "wma",
            "WAV-RIFF 16 bits" to "pcm",
            "AIFF" to "pcm",
            "DSF" to "dsd",
            "audio/x-ape" to "ape",
            "audio/x-wavpack" to "wavpack",
            "audio/eac3" to "eac3",
            "audio/ac3" to "ac3",
            "audio/vnd.dts" to "dts",
            "audio/x-tta" to "tta",
            "audio/x-musepack" to "mpc",
            "audio/amr" to "amr",
            "audio/mpeg" to "mp3",
            "audio/mp4" to "aac",
        )
        cases.forEach { (raw, codec) -> assertEquals(raw, codec, FormatDetection.codecForEncoding(raw)) }
        assertNull(FormatDetection.codecForEncoding(null))
        assertNull(FormatDetection.codecForEncoding("  "))
        assertNull(FormatDetection.codecForEncoding("audio/x-matroska"))
    }

    @Test
    fun extensionCodecs() {
        val cases = mapOf(
            "mp3" to "mp3", "mp2" to "mp2", "flac" to "flac", "ogg" to "vorbis", "oga" to "vorbis", "opus" to "opus",
            "m4a" to "aac", "m4b" to "aac", "aac" to "aac", "wav" to "pcm", "aiff" to "pcm", "ape" to "ape",
            "wv" to "wavpack", "tta" to "tta", "mpc" to "mpc", "ac3" to "ac3", "eac3" to "eac3", "dts" to "dts",
            "dsf" to "dsd", "dff" to "dsd", "wma" to "wma", "amr" to "amr", "MP3" to "mp3",
        )
        cases.forEach { (ext, codec) -> assertEquals(ext, codec, FormatDetection.codecForExtension(ext)) }
        assertNull(FormatDetection.codecForExtension("mka"))
    }

    @Test
    fun codecPriority() {
        assertEquals("alac", FormatDetection.detectCodec("/a.m4a", "AAC", "alac"))
        assertEquals("flac", FormatDetection.detectCodec("/a.ogg", "FLAC 24 bits", null))
        assertEquals("ape", FormatDetection.detectCodec("/a.ape", null, null))
        assertNull(FormatDetection.detectCodec("/a.mka", "weird", null))
    }

    @Test
    fun drmRules() {
        assertTrue(FormatDetection.isDrmProtected("/a.m4p", null))
        assertFalse(FormatDetection.isDrmProtected("/a.m4p", false))
        assertTrue(FormatDetection.isDrmProtected("/a.m4a", true))
        assertFalse(FormatDetection.isDrmProtected("/a.m4a", null))
    }
}
