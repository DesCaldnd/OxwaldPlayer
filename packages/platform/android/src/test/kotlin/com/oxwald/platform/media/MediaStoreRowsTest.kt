package com.oxwald.platform.media

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MediaStoreRowsTest {
    private val full = MediaStoreRow(
        id = 7,
        data = "/storage/emulated/0/Music/a.flac",
        size = 1234,
        dateModifiedSec = 1_700_000_000,
        durationMs = 200_000,
        title = "Song",
        artist = "<unknown>",
        album = "  Album ",
        mimeType = "audio/flac",
        isMusic = true,
    )

    @Test
    fun rowToEntryWire() {
        assertEquals(
            mapOf(
                "id" to 7L,
                "path" to "/storage/emulated/0/Music/a.flac",
                "size" to 1234L,
                "mtimeMs" to 1_700_000_000_000L,
                "durationMs" to 200_000L,
                "title" to "Song",
                "artist" to null,
                "album" to "Album",
                "mimeType" to "audio/flac",
                "isMusic" to true,
                "isAudiobook" to false,
                "isPodcast" to false,
            ),
            MediaStoreRows.toWire(full),
        )
    }

    @Test
    fun nullColumnsBecomeZeroOrNull() {
        val wire = MediaStoreRows.toWire(MediaStoreRow(id = 1, data = "/x.mp3", size = -5, title = " "))!!
        assertEquals(0L, wire["size"])
        assertEquals(0L, wire["mtimeMs"])
        assertEquals(0L, wire["durationMs"])
        assertNull(wire["title"])
        assertNull(wire["mimeType"])
    }

    @Test
    fun pathFromRelativePathWhenDataMissing() {
        val primary = MediaStoreRow(id = 1, data = null, relativePath = "Audiobooks/Book", displayName = "01.m4b",
            volumeName = "external_primary")
        assertEquals("/storage/emulated/0/Audiobooks/Book/01.m4b", MediaStoreRows.resolvePath(primary))
        val sd = primary.copy(relativePath = "/Music/", volumeName = "1a2b-3c4d", displayName = "x.mp3")
        assertEquals("/storage/1A2B-3C4D/Music/x.mp3", MediaStoreRows.resolvePath(sd))
        val root = primary.copy(relativePath = null, volumeName = null, displayName = "r.ogg", data = "  ")
        assertEquals("/storage/emulated/0/r.ogg", MediaStoreRows.resolvePath(root))
        val ext = primary.copy(volumeName = "external")
        assertEquals("/storage/emulated/0/Audiobooks/Book/01.m4b", MediaStoreRows.resolvePath(ext))
    }

    @Test
    fun noPathMeansNoEntry() {
        assertNull(MediaStoreRows.toWire(MediaStoreRow(id = 1, data = null, displayName = null)))
        assertNull(MediaStoreRows.toWire(MediaStoreRow(id = 1, data = "relative.mp3", displayName = " ")))
    }

    @Test
    fun paging() {
        val rows = (1L..5L).map { full.copy(id = it, data = "/m/$it.mp3") }
        val first = MediaStoreRows.page(rows.take(3), pageSize = 2, afterId = 0)
        assertEquals(2, first.rows.size)
        assertEquals(2L, first.lastId)
        assertTrue(first.hasMore)
        val last = MediaStoreRows.page(rows.drop(3), pageSize = 2, afterId = 3)
        assertEquals(5L, last.lastId)
        assertFalse(last.hasMore)
        val empty = MediaStoreRows.page(emptyList(), pageSize = 2, afterId = 9)
        assertEquals(mapOf("rows" to emptyList<Any>(), "lastId" to 9L, "hasMore" to false), empty.toWire())
    }

    @Test
    fun pageWithUnmappableRowStillAdvances() {
        val rows = listOf(MediaStoreRow(id = 4, data = null), full.copy(id = 6))
        val page = MediaStoreRows.page(rows, pageSize = 5, afterId = 0)
        assertEquals(1, page.rows.size)
        assertEquals(6L, page.lastId)
    }

    @Test
    fun pageSizeClamp() {
        assertEquals(MediaStoreRows.DEFAULT_PAGE_SIZE, MediaStoreRows.clampPageSize(null))
        assertEquals(1, MediaStoreRows.clampPageSize(0))
        assertEquals(MediaStoreRows.MAX_PAGE_SIZE, MediaStoreRows.clampPageSize(1_000_000))
        assertEquals(300, MediaStoreRows.clampPageSize(300))
    }
}
