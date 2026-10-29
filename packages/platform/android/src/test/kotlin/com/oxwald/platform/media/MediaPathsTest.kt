package com.oxwald.platform.media

import com.oxwald.platform.tags.FileOpResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MediaPathsTest {
    @Test
    fun locatePrimaryAndSdCard() {
        assertEquals(
            MediaLocation("external_primary", "Music/Album/", "01 Song.mp3"),
            MediaPaths.locate("/storage/emulated/0/Music/Album/01 Song.mp3"),
        )
        assertEquals(MediaLocation("external_primary", "", "a.flac"), MediaPaths.locate("/storage/emulated/10/a.flac"))
        assertEquals(
            MediaLocation("1a2b-3c4d", "Download/", "x.m4a"),
            MediaPaths.locate("/storage/1A2B-3C4D/Download/x.m4a"),
        )
        assertNull(MediaPaths.locate("/data/user/0/app/files/a.mp3"))
        assertNull(MediaPaths.locate("/storage/emulated/0/Music/"))
    }

    @Test
    fun locateIsTheInverseOfResolvePath() {
        for (path in listOf("/storage/emulated/0/Music/A/b.mp3", "/storage/ABCD-1234/x/y/z.ogg")) {
            val loc = MediaPaths.locate(path)!!
            val row = MediaStoreRow(1, null, loc.relativePath, loc.displayName, loc.volumeName)
            assertEquals(path, MediaStoreRows.resolvePath(row))
        }
    }

    @Test
    fun accessPolicy() {
        assertEquals(FileAccess.DIRECT, MediaPaths.access(26, false))
        assertEquals(FileAccess.DIRECT, MediaPaths.access(29, false))
        assertEquals(FileAccess.CONSENT, MediaPaths.access(30, false))
        assertEquals(FileAccess.DIRECT, MediaPaths.access(34, true))
    }

    @Test
    fun queryHelpers() {
        assertEquals("?,?,?", MediaPaths.placeholders(3))
        val chunks = MediaPaths.chunks((0 until 1201).map { "p$it" } + "p0")
        assertEquals(listOf(500, 500, 201), chunks.map { it.size })
    }

    @Test
    fun planAndBatchResults() {
        val paths = listOf("/gone.mp3", "/private.mp3", "/a.mp3", "/a.mp3")
        val plan = FileBatch.plan(paths, { it != "/gone.mp3" }, mapOf("/a.mp3" to "content://1"))
        assertEquals(listOf(0), plan.missing)
        assertEquals(listOf(1), plan.direct)
        assertEquals(mapOf(2 to "content://1", 3 to "content://1"), plan.consent)

        val batch = FileBatch(paths)
        batch.fail(0, java.io.FileNotFoundException("Not a file: /gone.mp3"))
        batch.fail(1, FileOpResult.DECLINED, "Declined by the user")
        batch.ok(2)
        assertEquals(FileOpResult("/a.mp3"), batch[2])
        assertNull(batch[3])
        val wire = batch.toWire()
        assertEquals(
            mapOf("path" to "/gone.mp3", "ok" to false, "code" to "not_found", "error" to "Not a file: /gone.mp3"),
            wire[0],
        )
        assertEquals("declined", wire[1]["code"])
        assertEquals(mapOf("path" to "/a.mp3", "ok" to true), wire[2])
        assertEquals("not processed", wire[3]["error"])
        batch.ok(3)
        assertEquals(listOf("/a.mp3"), batch.okPaths())
    }
}
