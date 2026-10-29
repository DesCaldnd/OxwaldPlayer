package com.oxwald.platform.tags

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.io.OutputStream

/** Writes tags to copies of the ffmpeg fixtures (`src/test/resources/tags`) and reads them back with the reader. */
class TagWriterTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private fun fixture(name: String) = File(javaClass.getResource("/tags/$name")!!.toURI())

    private fun copy(name: String): File = fixture(name).copyTo(File(tmp.root, name))

    private val noFallback: (String) -> Pair<TrackTags, String?> = { error("fallback must not run") }

    private fun read(f: File) = TagPipeline.read(f.path, noFallback)

    private val cover: ByteArray by lazy { JaudiotaggerReader.artwork(fixture("tagged.mp3"))!! }

    private fun edit(path: String, cover: CoverChange = CoverChange.Keep) = TagEdit(
        path,
        mapOf(
            TagField.TITLE to "Новое имя",
            TagField.ARTIST to "Writer",
            TagField.ALBUM_ARTIST to "Various Writers",
            TagField.ALBUM to "Edited",
            TagField.YEAR to "1999",
            TagField.GENRE to "Jazz",
            TagField.TRACK_NO to "7",
            TagField.DISC_NO to "2",
        ),
        cover,
    )

    private fun assertEdited(t: TrackTags) {
        assertEquals("Новое имя", t.title)
        assertEquals("Writer", t.artist)
        assertEquals("Various Writers", t.albumArtist)
        assertEquals("Edited", t.album)
        assertEquals(1999, t.year)
        assertEquals("Jazz", t.genre)
        assertEquals(7, t.trackNo)
        assertEquals(2, t.discNo)
    }

    @Test
    fun mp3AllFieldsAndCoverRemoval() {
        val f = copy("tagged.mp3")
        val before = read(f)
        assertTrue(before.hasEmbeddedCover)
        JaudiotaggerWriter.write(f, edit(f.path, CoverChange.Remove))
        val t = read(f)
        assertEdited(t)
        assertFalse(t.hasEmbeddedCover)
        assertEquals("Plain words", t.lyrics) // untouched frames survive
        assertTrue("duration ${t.durationMs}", t.durationMs in 1800L..2300L)
    }

    @Test
    fun flacFieldsAndNewCover() {
        val f = copy("lyrics.flac")
        JaudiotaggerWriter.write(f, edit(f.path, CoverChange.Set(cover)))
        val t = read(f)
        assertEdited(t)
        assertTrue(t.hasEmbeddedCover)
        assertArrayEquals(cover, JaudiotaggerReader.artwork(f))
    }

    @Test
    fun m4aFieldsAndCoverReplace() {
        val f = copy("plain.m4a")
        JaudiotaggerWriter.write(f, edit(f.path, CoverChange.Set(cover)))
        val t = read(f)
        assertEdited(t)
        assertArrayEquals(cover, JaudiotaggerReader.artwork(f))
        // Replacing keeps exactly one picture.
        JaudiotaggerWriter.write(f, TagEdit(f.path, emptyMap(), CoverChange.Set(cover)))
        assertEquals(1, org.jaudiotagger.audio.AudioFileIO.read(f).tag.artworkList.size)
    }

    @Test
    fun oggVorbisFieldsAndCover() {
        val f = copy("vorbis.ogg")
        assertEquals("Ogg Artist", read(f).artist)
        JaudiotaggerWriter.write(f, edit(f.path, CoverChange.Set(cover)))
        assertEdited(read(f))
        assertArrayEquals(cover, JaudiotaggerReader.artwork(f))
        JaudiotaggerWriter.write(f, TagEdit(f.path, emptyMap(), CoverChange.Remove))
        assertFalse(read(f).hasEmbeddedCover)
    }

    @Test
    fun nullRemovesFieldsAndAbsentKeysAreKept() {
        val f = copy("tagged.mp3")
        JaudiotaggerWriter.write(f, TagEdit(f.path, mapOf(TagField.GENRE to null, TagField.TRACK_NO to null)))
        val t = read(f)
        assertEquals("", t.genre)
        assertNull(t.trackNo)
        assertEquals("Song Title", t.title)
        assertEquals("The Artist", t.artist)
        assertEquals(2004, t.year)
        assertTrue(t.hasEmbeddedCover)
    }

    @Test
    fun emptyEditDoesNotTouchTheFile() {
        val f = copy("tagged.mp3")
        val bytes = f.readBytes()
        JaudiotaggerWriter.write(f, TagEdit(f.path, emptyMap()))
        assertArrayEquals(bytes, f.readBytes())
    }

    @Test
    fun errors() {
        expect<FileNotFoundException> { JaudiotaggerWriter.write(File(tmp.root, "none.mp3"), edit("x")) }
        val opus = File(tmp.root, "a.opus").apply { writeBytes(ByteArray(10)) }
        expect<UnsupportedOperationException> { JaudiotaggerWriter.write(opus, edit(opus.path)) }
        val garbage = copy("garbage.mp3")
        expect<Exception> { JaudiotaggerWriter.write(garbage, edit(garbage.path)) }
    }

    @Test
    fun viaCopyWritesBackThroughTheStreams() {
        val original = copy("tagged.mp3")
        val cache = File(tmp.root, "cache")
        JaudiotaggerWriter.writeViaCopy(
            cache,
            "tagged.mp3",
            edit(original.path, CoverChange.Remove),
            read = { original.inputStream() },
            openSink = { original.outputStream() }, // truncating, like "wt"
        )
        assertEdited(read(original))
        assertFalse(read(original).hasEmbeddedCover)
        assertTrue("cache copy deleted", cache.listFiles().isNullOrEmpty())
    }

    @Test
    fun viaCopyNeverOpensTheSinkWhenTheEditFails() {
        val garbage = fixture("garbage.mp3")
        var opened = false
        val cache = File(tmp.root, "cache")
        expect<Exception> {
            JaudiotaggerWriter.writeViaCopy(cache, "garbage.mp3", edit("g"), { garbage.inputStream() }) {
                opened = true
                ByteArrayOutputStream()
            }
        }
        assertFalse(opened)
        assertTrue(cache.listFiles().isNullOrEmpty())
    }

    @Test
    fun viaCopyPropagatesSinkErrors() {
        val original = fixture("tagged.mp3")
        val sink = object : OutputStream() {
            override fun write(b: Int) = Unit
            override fun write(b: ByteArray, off: Int, len: Int) = throw IOException("disk full")
        }
        expect<IOException> {
            JaudiotaggerWriter.writeViaCopy(File(tmp.root, "c"), "t.mp3", edit("t"), { original.inputStream() }) {
                sink
            }
        }
    }

    @Test
    fun helpers() {
        assertEquals("01_Song__.mp3", JaudiotaggerWriter.safeName("/a/01 Song ü.mp3"))
        assertEquals("file", JaudiotaggerWriter.safeName("dir/"))
        assertEquals("image/jpeg", JaudiotaggerWriter.imageMime(cover))
        val png = byteArrayOf(0x89.toByte(), 'P'.code.toByte(), 'N'.code.toByte(), 'G'.code.toByte(), 13, 10, 26, 10)
        assertEquals("image/png", JaudiotaggerWriter.imageMime(png))
        assertEquals("image/webp", JaudiotaggerWriter.imageMime("RIFF\u0000\u0000\u0000\u0000WEBP".toByteArray()))
        assertEquals("image/gif", JaudiotaggerWriter.imageMime("GIF89a".toByteArray()))
        val (w, h) = JaudiotaggerWriter.imageSize(cover)
        assertTrue("jpeg size $w x $h", w > 0 && h > 0)
        val ihdr = png + byteArrayOf(0, 0, 0, 13, 'I'.code.toByte(), 'H'.code.toByte(), 'D'.code.toByte(),
            'R'.code.toByte(), 0, 0, 1, 0, 0, 0, 0, 64)
        assertEquals(256 to 64, JaudiotaggerWriter.imageSize(ihdr))
        assertEquals(0 to 0, JaudiotaggerWriter.imageSize(png))
        assertEquals(0 to 0, JaudiotaggerWriter.imageSize(byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0)))
    }

    @Test
    fun tagEditFromWire() {
        val e = TagEdit.fromWire(
            mapOf(
                "path" to "/a.mp3",
                "fields" to mapOf("title" to "  T  ", "year" to 2001, "trackNo" to 0, "genre" to "", "discNo" to null),
                "cover" to byteArrayOf(1, 2),
            ),
        )
        assertEquals("/a.mp3", e.path)
        assertEquals(
            mapOf(TagField.TITLE to "T", TagField.YEAR to "2001", TagField.TRACK_NO to null, TagField.GENRE to null,
                TagField.DISC_NO to null),
            e.fields,
        )
        assertArrayEquals(byteArrayOf(1, 2), (e.cover as CoverChange.Set).bytes)
        assertEquals(CoverChange.Remove, TagEdit.fromWire(mapOf("path" to "/a", "removeCover" to true)).cover)
        val keep = TagEdit.fromWire(mapOf("path" to "/a"))
        assertEquals(CoverChange.Keep, keep.cover)
        assertTrue(keep.isEmpty)
        assertEquals(TagField.ALBUM_ARTIST, TagField.fromWire("albumArtist"))

        for (bad in listOf(
            "junk",
            mapOf("fields" to emptyMap<String, Any>()),
            mapOf("path" to " "),
            mapOf("path" to "/a", "fields" to "x"),
            mapOf("path" to "/a", "fields" to mapOf("comment" to "x")),
            mapOf("path" to "/a", "fields" to mapOf("year" to "1999")),
            mapOf("path" to "/a", "fields" to mapOf("title" to 5)),
            mapOf("path" to "/a", "cover" to "x"),
            mapOf("path" to "/a", "cover" to ByteArray(0)),
        )) {
            expect<IllegalArgumentException> { TagEdit.fromWire(bad) }
        }
    }

    @Test
    fun fileOpResults() {
        assertEquals(mapOf("path" to "/a", "ok" to true), FileOpResult("/a").toWire())
        assertEquals("not_found", FileOpResult.failure("/a", FileNotFoundException("x")).code)
        assertEquals("unsupported", FileOpResult.failure("/a", UnsupportedOperationException("x")).code)
        assertEquals("unsupported", FileOpResult.failure("/a", IllegalArgumentException("x")).code)
        val f = FileOpResult.failure("/a", IOException())
        assertEquals("failed", f.code)
        assertEquals("IOException", f.error)
        assertEquals("declined", FileOpResult("/a", FileOpResult.DECLINED).toWire()["error"])
    }

    private inline fun <reified T : Throwable> expect(block: () -> Unit) {
        try {
            block()
        } catch (t: Throwable) {
            if (t is T) return
            fail("expected ${T::class.simpleName}, got $t")
        }
        fail("expected ${T::class.simpleName}")
    }
}
