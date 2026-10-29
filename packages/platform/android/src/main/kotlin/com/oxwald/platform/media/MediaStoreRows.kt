package com.oxwald.platform.media

import java.util.Locale

/** One raw `MediaStore.Audio.Media` row (cursor values; null when the column is absent or NULL). */
data class MediaStoreRow(
    val id: Long,
    val data: String?,
    val relativePath: String? = null,
    val displayName: String? = null,
    val volumeName: String? = null,
    val size: Long? = null,
    val dateModifiedSec: Long? = null,
    val durationMs: Long? = null,
    val title: String? = null,
    val artist: String? = null,
    val album: String? = null,
    val mimeType: String? = null,
    val isMusic: Boolean = false,
    val isAudiobook: Boolean = false,
    val isPodcast: Boolean = false,
)

/** One page of `queryAudio`: rows with `_id > afterId`, ascending. */
data class MediaStorePage(val rows: List<Map<String, Any?>>, val lastId: Long, val hasMore: Boolean) {
    fun toWire(): Map<String, Any?> = mapOf("rows" to rows, "lastId" to lastId, "hasMore" to hasMore)
}

object MediaStoreRows {
    const val DEFAULT_PAGE_SIZE = 2000
    const val MAX_PAGE_SIZE = 5000
    private const val PRIMARY_ROOT = "/storage/emulated/0/"

    /**
     * Absolute path: `_data` when present (still filled, read-only, on every API level), otherwise
     * volume root + RELATIVE_PATH + DISPLAY_NAME (`external_primary` → /storage/emulated/0, an SD card volume such as
     * `1a2b-3c4d` → /storage/1A2B-3C4D).
     */
    fun resolvePath(row: MediaStoreRow): String? {
        row.data?.trim()?.takeIf { it.startsWith("/") }?.let { return it }
        val name = row.displayName?.takeIf { it.isNotBlank() } ?: return null
        val rel = row.relativePath.orEmpty().trimStart('/').let { if (it.isEmpty() || it.endsWith("/")) it else "$it/" }
        val volume = row.volumeName?.lowercase(Locale.ROOT)
        val root = when {
            volume == null || volume == "external_primary" || volume == "external" -> PRIMARY_ROOT
            else -> "/storage/${volume.uppercase(Locale.ROOT)}/"
        }
        return root + rel + name
    }

    private fun text(raw: String?): String? = raw?.trim()?.takeIf { it.isNotEmpty() && it != "<unknown>" }

    /** Wire map for Dart's `MediaStoreEntry`; null when no path can be derived. */
    fun toWire(row: MediaStoreRow): Map<String, Any?>? {
        val path = resolvePath(row) ?: return null
        return mapOf(
            "id" to row.id,
            "path" to path,
            "size" to (row.size ?: 0L).coerceAtLeast(0L),
            "mtimeMs" to (row.dateModifiedSec ?: 0L).coerceAtLeast(0L) * 1000,
            "durationMs" to (row.durationMs ?: 0L).coerceAtLeast(0L),
            "title" to text(row.title),
            "artist" to text(row.artist),
            "album" to text(row.album),
            "mimeType" to text(row.mimeType),
            "isMusic" to row.isMusic,
            "isAudiobook" to row.isAudiobook,
            "isPodcast" to row.isPodcast,
        )
    }

    fun clampPageSize(requested: Int?): Int = (requested ?: DEFAULT_PAGE_SIZE).coerceIn(1, MAX_PAGE_SIZE)

    /**
     * Builds a page from up to `pageSize + 1` rows read in `_id` order: the extra row only signals that more exist.
     */
    fun page(rows: List<MediaStoreRow>, pageSize: Int, afterId: Long): MediaStorePage {
        val taken = rows.take(pageSize)
        return MediaStorePage(
            rows = taken.mapNotNull { toWire(it) },
            lastId = taken.lastOrNull()?.id ?: afterId,
            hasMore = rows.size > pageSize,
        )
    }
}
