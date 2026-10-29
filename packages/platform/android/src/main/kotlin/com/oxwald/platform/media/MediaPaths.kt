package com.oxwald.platform.media

import java.util.Locale

/** MediaStore location of a file: `VOLUME_NAME`, `RELATIVE_PATH` (with trailing slash), `DISPLAY_NAME`. */
data class MediaLocation(val volumeName: String, val relativePath: String, val displayName: String)

/** How a batch of file edits/deletes reaches the files. */
enum class FileAccess {
    /** `java.io.File` on the real path: API ≤ 29 (WRITE_EXTERNAL_STORAGE) or "All files access" on 30+. */
    DIRECT,

    /** One `MediaStore.createWriteRequest`/`createDeleteRequest` consent dialog for the batch, then content URIs. */
    CONSENT,
}

/** Pure path ↔ MediaStore helpers (inverse of [MediaStoreRows.resolvePath]). */
object MediaPaths {
    private val primary = Regex("^/storage/emulated/\\d+/")
    private val sdCard = Regex("^/storage/([0-9A-Fa-f]{4}-[0-9A-Fa-f]{4})/")

    /** SQLite's default host-parameter limit is 999; stay well below it per `IN (…)` query. */
    const val QUERY_CHUNK = 500

    /** Null for paths outside the shared volumes (app-private dirs, /sdcard symlinks are not normalized). */
    fun locate(path: String): MediaLocation? {
        val name = path.substringAfterLast('/').takeIf { it.isNotEmpty() } ?: return null
        val (volume, rest) = primary.find(path)?.let { "external_primary" to path.substring(it.range.last + 1) }
            ?: sdCard.find(path)?.let { it.groupValues[1].lowercase(Locale.ROOT) to path.substring(it.range.last + 1) }
            ?: return null
        val dir = rest.substringBeforeLast('/', "")
        return MediaLocation(volume, if (dir.isEmpty()) "" else "$dir/", name)
    }

    fun access(sdkInt: Int, isExternalStorageManager: Boolean): FileAccess =
        if (sdkInt <= 29 || isExternalStorageManager) FileAccess.DIRECT else FileAccess.CONSENT

    /** `?,?,?` for an `IN (…)` clause. */
    fun placeholders(n: Int): String = List(n) { "?" }.joinToString(",")

    fun <T> chunks(items: List<T>): List<List<T>> = items.distinct().chunked(QUERY_CHUNK)
}
