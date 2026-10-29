package com.oxwald.platform.media

import com.oxwald.platform.tags.FileOpResult

/** Indices of a batch split by how each file is reached under [FileAccess.CONSENT]. */
data class ConsentPlan<U>(
    /** The file does not exist. */
    val missing: List<Int>,
    /** Exists but is not in MediaStore: only direct `File` access can work (app-owned / app-private dirs). */
    val direct: List<Int>,
    /** In MediaStore: index → content URI, all covered by one consent dialog. */
    val consent: Map<Int, U>,
)

/** Per-file results of a batch, in input order (duplicates included). Thread-safe enough for one batch. */
class FileBatch(val paths: List<String>) {
    private val results = arrayOfNulls<FileOpResult>(paths.size)

    operator fun set(index: Int, result: FileOpResult) {
        results[index] = result
    }

    operator fun get(index: Int): FileOpResult? = results[index]

    fun ok(index: Int) = set(index, FileOpResult(paths[index]))

    fun fail(index: Int, code: String, message: String) = set(index, FileOpResult(paths[index], code, message))

    fun fail(index: Int, t: Throwable) = set(index, FileOpResult.failure(paths[index], t))

    /** Unset entries become `failed` (should not happen). */
    fun toWire(): List<Map<String, Any?>> = paths.indices.map { i ->
        (results[i] ?: FileOpResult(paths[i], FileOpResult.FAILED, "not processed")).toWire()
    }

    /** Paths of successful entries (for the media scanner). */
    fun okPaths(): List<String> = paths.indices.filter { results[it]?.ok == true }.map { paths[it] }.distinct()

    companion object {
        fun <U> plan(paths: List<String>, exists: (String) -> Boolean, uris: Map<String, U>): ConsentPlan<U> {
            val missing = ArrayList<Int>()
            val direct = ArrayList<Int>()
            val consent = LinkedHashMap<Int, U>()
            paths.forEachIndexed { i, p ->
                val uri = uris[p]
                when {
                    !exists(p) -> missing += i
                    uri == null -> direct += i
                    else -> consent[i] = uri
                }
            }
            return ConsentPlan(missing, direct, consent)
        }
    }
}
