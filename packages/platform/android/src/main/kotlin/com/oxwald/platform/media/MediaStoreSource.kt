package com.oxwald.platform.media

import android.content.ContentResolver
import android.database.ContentObserver
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore

/**
 * Lists every audio row of MediaStore (music, audiobooks, podcasts, ringtones…: the Dart side filters by duration)
 * in `_id` pages, and watches the collection for changes. Thin wrapper: row mapping lives in [MediaStoreRows].
 */
class MediaStoreSource(private val resolver: ContentResolver) {
    private val uri: Uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
    private var observer: ContentObserver? = null

    @Suppress("DEPRECATION") // DATA is deprecated for writes but still returned (read-only) on API 29+.
    private val projection: Array<String> = buildList {
        add(MediaStore.Audio.Media._ID)
        add(MediaStore.Audio.Media.DATA)
        add(MediaStore.Audio.Media.SIZE)
        add(MediaStore.Audio.Media.DATE_MODIFIED)
        add(MediaStore.Audio.Media.DURATION)
        add(MediaStore.Audio.Media.TITLE)
        add(MediaStore.Audio.Media.ARTIST)
        add(MediaStore.Audio.Media.ALBUM)
        add(MediaStore.Audio.Media.MIME_TYPE)
        add(MediaStore.Audio.Media.DISPLAY_NAME)
        add(MediaStore.Audio.Media.IS_MUSIC)
        add(MediaStore.Audio.Media.IS_PODCAST)
        if (Build.VERSION.SDK_INT >= 29) {
            add(MediaStore.Audio.Media.RELATIVE_PATH)
            add(MediaStore.Audio.Media.VOLUME_NAME)
            add(MediaStore.Audio.Media.IS_AUDIOBOOK)
        }
    }.toTypedArray()

    /** Rows with `_id > afterId`, ascending; blocking (call off the main thread). */
    fun queryPage(afterId: Long, pageSize: Int): MediaStorePage {
        val limit = pageSize + 1
        val selection = "${MediaStore.Audio.Media._ID} > ?"
        val args = arrayOf(afterId.toString())
        val order = "${MediaStore.Audio.Media._ID} ASC"
        val cursor = if (Build.VERSION.SDK_INT >= 30) {
            val bundle = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, args)
                putString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER, order)
                putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
            }
            resolver.query(uri, projection, bundle, null)
        } else {
            // Older providers ignore QUERY_ARG_LIMIT; the cursor window is filled lazily and we stop reading at limit.
            resolver.query(uri, projection, selection, args, order)
        }
        val rows = ArrayList<MediaStoreRow>(limit)
        cursor?.use { c ->
            val col = Columns(c)
            while (rows.size < limit && c.moveToNext()) rows += col.row(c)
        }
        return MediaStoreRows.page(rows, pageSize, afterId)
    }

    /** Starts the ContentObserver; [onChange] runs on the main thread, possibly in bursts. */
    fun startWatching(onChange: () -> Unit) {
        stopWatching()
        val o = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) = onChange()
        }
        resolver.registerContentObserver(uri, true, o)
        observer = o
    }

    fun stopWatching() {
        observer?.let { resolver.unregisterContentObserver(it) }
        observer = null
    }

    private class Columns(c: Cursor) {
        @Suppress("DEPRECATION")
        val data = c.getColumnIndex(MediaStore.Audio.Media.DATA)
        val id = c.getColumnIndex(MediaStore.Audio.Media._ID)
        val size = c.getColumnIndex(MediaStore.Audio.Media.SIZE)
        val modified = c.getColumnIndex(MediaStore.Audio.Media.DATE_MODIFIED)
        val duration = c.getColumnIndex(MediaStore.Audio.Media.DURATION)
        val title = c.getColumnIndex(MediaStore.Audio.Media.TITLE)
        val artist = c.getColumnIndex(MediaStore.Audio.Media.ARTIST)
        val album = c.getColumnIndex(MediaStore.Audio.Media.ALBUM)
        val mime = c.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)
        val displayName = c.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
        val isMusic = c.getColumnIndex(MediaStore.Audio.Media.IS_MUSIC)
        val isPodcast = c.getColumnIndex(MediaStore.Audio.Media.IS_PODCAST)
        val relativePath = c.getColumnIndex("relative_path")
        val volume = c.getColumnIndex("volume_name")
        val isAudiobook = c.getColumnIndex("is_audiobook")

        fun row(c: Cursor) = MediaStoreRow(
            id = c.getLong(id),
            data = str(c, data),
            relativePath = str(c, relativePath),
            displayName = str(c, displayName),
            volumeName = str(c, volume),
            size = long(c, size),
            dateModifiedSec = long(c, modified),
            durationMs = long(c, duration),
            title = str(c, title),
            artist = str(c, artist),
            album = str(c, album),
            mimeType = str(c, mime),
            isMusic = (long(c, isMusic) ?: 0L) != 0L,
            isAudiobook = (long(c, isAudiobook) ?: 0L) != 0L,
            isPodcast = (long(c, isPodcast) ?: 0L) != 0L,
        )

        private fun str(c: Cursor, i: Int): String? = if (i < 0 || c.isNull(i)) null else c.getString(i)

        private fun long(c: Cursor, i: Int): Long? = if (i < 0 || c.isNull(i)) null else c.getLong(i)
    }
}
