package com.oxwald.platform.tags

/** Fields the batch tag editor (screen 04) writes. [wire] is the channel key. */
enum class TagField(val wire: String, val numeric: Boolean = false) {
    TITLE("title"),
    ARTIST("artist"),
    ALBUM_ARTIST("albumArtist"),
    ALBUM("album"),
    YEAR("year", numeric = true),
    GENRE("genre"),
    TRACK_NO("trackNo", numeric = true),
    DISC_NO("discNo", numeric = true);

    companion object {
        fun fromWire(key: String): TagField? = entries.firstOrNull { it.wire == key }
    }
}

/** What to do with the embedded cover. */
sealed interface CoverChange {
    data object Keep : CoverChange
    data object Remove : CoverChange
    class Set(val bytes: ByteArray) : CoverChange
}

/**
 * One file's edit. [fields] holds only the fields to change: a value sets the field, null removes it (blank text and
 * non-positive numbers are treated as null).
 */
class TagEdit(val path: String, val fields: Map<TagField, String?>, val cover: CoverChange = CoverChange.Keep) {
    val isEmpty: Boolean get() = fields.isEmpty() && cover == CoverChange.Keep

    companion object {
        /**
         * Parses `{path, fields: {title: "x", year: 2004, trackNo: null, …}, cover?: bytes, removeCover?: bool}`.
         * Throws [IllegalArgumentException] for a missing path, an unknown field or a value of the wrong type.
         */
        fun fromWire(raw: Any?): TagEdit {
            val m = raw as? Map<*, *> ?: throw IllegalArgumentException("edit must be a map")
            val path = (m["path"] as? String)?.takeIf { it.isNotBlank() }
                ?: throw IllegalArgumentException("edit.path is required")
            val fields = LinkedHashMap<TagField, String?>()
            val rawFields = m["fields"] ?: emptyMap<String, Any?>()
            require(rawFields is Map<*, *>) { "edit.fields must be a map" }
            for ((k, v) in rawFields) {
                val field = (k as? String)?.let(TagField::fromWire)
                    ?: throw IllegalArgumentException("Unknown tag field: $k")
                fields[field] = normalize(field, v)
            }
            val cover = when {
                m["removeCover"] == true -> CoverChange.Remove
                m["cover"] is ByteArray -> (m["cover"] as ByteArray).let {
                    require(it.isNotEmpty()) { "edit.cover is empty" }
                    CoverChange.Set(it)
                }
                m["cover"] == null -> CoverChange.Keep
                else -> throw IllegalArgumentException("edit.cover must be bytes")
            }
            return TagEdit(path, fields, cover)
        }

        private fun normalize(field: TagField, v: Any?): String? = when {
            v == null -> null
            field.numeric -> when (v) {
                is Number -> v.toLong().takeIf { it > 0 }?.toString()
                else -> throw IllegalArgumentException("${field.wire} must be an integer")
            }
            v is String -> v.trim().takeIf { it.isNotEmpty() }
            else -> throw IllegalArgumentException("${field.wire} must be a string")
        }
    }
}

/** Per-file result of a write/delete batch: `{path, ok}` or `{path, ok: false, code, error}`. */
data class FileOpResult(val path: String, val code: String = OK, val error: String? = null) {
    val ok: Boolean get() = code == OK

    fun toWire(): Map<String, Any?> = buildMap {
        put("path", path)
        put("ok", ok)
        if (!ok) {
            put("code", code)
            put("error", error ?: code)
        }
    }

    companion object {
        const val OK = "ok"
        const val DECLINED = "declined"
        const val NOT_FOUND = "not_found"
        const val UNSUPPORTED = "unsupported"
        const val FAILED = "failed"

        fun failure(path: String, t: Throwable): FileOpResult = FileOpResult(
            path,
            when (t) {
                is java.io.FileNotFoundException -> NOT_FOUND
                is IllegalArgumentException, is UnsupportedOperationException -> UNSUPPORTED
                else -> FAILED
            },
            t.message ?: t.javaClass.simpleName,
        )
    }
}
