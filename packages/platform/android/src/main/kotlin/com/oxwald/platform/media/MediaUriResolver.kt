package com.oxwald.platform.media

import android.content.ContentResolver
import android.content.ContentUris
import android.net.Uri
import android.os.Build
import android.provider.MediaStore

/**
 * Path → MediaStore content URI (`content://media/external/audio/media/<id>`). Looks up `_data` first (still filled,
 * read-only, on every API level), then, on API 29+, `VOLUME_NAME` + `RELATIVE_PATH` + `DISPLAY_NAME` for rows whose
 * `_data` is empty or differs (e.g. paths reached through a symlink). Blocking: call off the main thread.
 */
class MediaUriResolver(private val resolver: ContentResolver) {
    private val collection: Uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI

    /** Paths that are not in MediaStore are absent from the result. */
    fun resolve(paths: List<String>): Map<String, Uri> {
        val out = LinkedHashMap<String, Uri>()
        @Suppress("DEPRECATION")
        val data = MediaStore.Audio.Media.DATA
        for (chunk in MediaPaths.chunks(paths)) {
            resolver.query(
                collection,
                arrayOf(MediaStore.Audio.Media._ID, data),
                "$data IN (${MediaPaths.placeholders(chunk.size)})",
                chunk.toTypedArray(),
                null,
            )?.use { c ->
                while (c.moveToNext()) {
                    val path = c.getString(1) ?: continue
                    out[path] = ContentUris.withAppendedId(collection, c.getLong(0))
                }
            }
        }
        if (Build.VERSION.SDK_INT >= 29) {
            for (path in paths) {
                if (path in out) continue
                val loc = MediaPaths.locate(path) ?: continue
                byLocation(loc)?.let { out[path] = it }
            }
        }
        return out
    }

    private fun byLocation(loc: MediaLocation): Uri? {
        if (Build.VERSION.SDK_INT < 29) return null
        val volumeUri = MediaStore.Audio.Media.getContentUri(loc.volumeName)
        return runCatching {
            resolver.query(
                volumeUri,
                arrayOf(MediaStore.Audio.Media._ID),
                "${MediaStore.Audio.Media.RELATIVE_PATH} = ? AND ${MediaStore.Audio.Media.DISPLAY_NAME} = ?",
                arrayOf(loc.relativePath, loc.displayName),
                null,
            )?.use { c -> if (c.moveToFirst()) ContentUris.withAppendedId(volumeUri, c.getLong(0)) else null }
        }.getOrNull()
    }
}
