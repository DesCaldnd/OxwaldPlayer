package com.oxwald.platform.media

import android.app.PendingIntent
import android.content.Context
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import com.oxwald.platform.tags.FileOpResult
import com.oxwald.platform.tags.JaudiotaggerWriter
import com.oxwald.platform.tags.TagEdit
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Tag writing (§10.2) and file deletion for files the app may not own.
 *
 * Access ([MediaPaths.access]):
 *  - API ≤ 29 (WRITE_EXTERNAL_STORAGE, maxSdk 29) or "All files access": `java.io.File` in place.
 *  - API 30+: ONE `MediaStore.createWriteRequest` / `createDeleteRequest` dialog for the whole batch. Writes then go
 *    through the granted URI: JAudioTagger needs a seekable `File`, so the original is copied into
 *    `cacheDir/tag_edit`, edited there, re-parsed, and streamed back with `openOutputStream(uri, "wt")`
 *    ([JaudiotaggerWriter.writeViaCopy]). Risk: the write-back truncates the original first; if the process dies or
 *    storage fills up mid-copy the original is left truncated (the edited copy is also lost when the cache is
 *    cleared). Free space is checked first (cache needs one file size), and the copy is verified before the original
 *    is touched. Files missing from MediaStore fall back to direct `File` access (works for app-owned files only).
 *
 * MediaStore is refreshed with `MediaScannerConnection.scanFile` afterwards. Blocking work runs on a single
 * background thread (serializes batches); callbacks run on the main thread.
 */
class MediaFileOps(private val context: Context, private val consent: MediaConsent) {
    private val main = Handler(Looper.getMainLooper())
    private val io: ExecutorService =
        Executors.newSingleThreadExecutor { r -> Thread(r, "oxwald-file-ops").apply { isDaemon = true } }
    private val uris = MediaUriResolver(context.contentResolver)

    private fun access(): FileAccess = MediaPaths.access(
        Build.VERSION.SDK_INT,
        Build.VERSION.SDK_INT >= 30 && Environment.isExternalStorageManager(),
    )

    /** `edits` parsed by [TagEdit.fromWire]; per-file results in input order. */
    fun writeTags(edits: List<TagEdit>, callback: (Result<List<Map<String, Any?>>>) -> Unit) {
        val batch = FileBatch(edits.map { it.path })
        background(callback) {
            if (access() == FileAccess.DIRECT) {
                edits.forEachIndexed { i, e -> writeDirect(batch, i, e) }
                finish(batch, callback)
                return@background
            }
            val plan = FileBatch.plan(batch.paths, { File(it).isFile }, uris.resolve(batch.paths))
            plan.missing.forEach { batch.fail(it, FileNotFoundException("Not a file: ${batch.paths[it]}")) }
            plan.direct.forEach { writeDirect(batch, it, edits[it]) }
            // Edits that change nothing need no consent.
            val (noop, needed) = plan.consent.entries.partition { edits[it.key].isEmpty }
            noop.forEach { batch.ok(it.key) }
            val targets = needed.associate { it.key to it.value }
            withConsent(targets, batch, callback, ::writeRequest) {
                targets.forEach { (i, uri) -> writeViaUri(batch, i, edits[i], uri) }
                finish(batch, callback)
            }
        }
    }

    /** Per-file results; a file that is already gone counts as deleted (ok). */
    fun deleteFiles(paths: List<String>, callback: (Result<List<Map<String, Any?>>>) -> Unit) {
        val batch = FileBatch(paths)
        background(callback) {
            if (access() == FileAccess.DIRECT) {
                paths.indices.forEach { deleteDirect(batch, it) }
                finish(batch, callback)
                return@background
            }
            val plan = FileBatch.plan(paths, { File(it).exists() }, uris.resolve(paths))
            plan.missing.forEach { batch.ok(it) }
            plan.direct.forEach { deleteDirect(batch, it) }
            withConsent(plan.consent, batch, callback, ::deleteRequest) {
                // The system deleted the files when the user allowed it; check what is actually gone.
                plan.consent.keys.forEach { i ->
                    if (File(paths[i]).exists()) {
                        batch.fail(i, FileOpResult.FAILED, "Still present after the delete request")
                    } else {
                        batch.ok(i)
                    }
                }
                finish(batch, callback)
            }
        }
    }

    /** Path → content URI string, for paths found in MediaStore. */
    fun resolveUris(paths: List<String>, callback: (Result<Map<String, String>>) -> Unit) {
        io.execute {
            val r = runCatching { uris.resolve(paths).mapValues { it.value.toString() } }
            main.post { callback(r) }
        }
    }

    fun dispose() {
        io.shutdownNow()
    }

    private fun writeRequest(targets: List<Uri>): PendingIntent =
        if (Build.VERSION.SDK_INT >= 30) {
            MediaStore.createWriteRequest(context.contentResolver, targets)
        } else {
            throw UnsupportedOperationException("createWriteRequest needs API 30")
        }

    private fun deleteRequest(targets: List<Uri>): PendingIntent =
        if (Build.VERSION.SDK_INT >= 30) {
            MediaStore.createDeleteRequest(context.contentResolver, targets)
        } else {
            throw UnsupportedOperationException("createDeleteRequest needs API 30")
        }

    private fun writeDirect(batch: FileBatch, i: Int, edit: TagEdit) {
        try {
            JaudiotaggerWriter.write(File(edit.path), edit)
            batch.ok(i)
        } catch (t: Throwable) {
            batch.fail(i, t)
        }
    }

    private fun writeViaUri(batch: FileBatch, i: Int, edit: TagEdit, uri: Uri) {
        val resolver = context.contentResolver
        val file = File(edit.path)
        try {
            val cache = File(context.cacheDir, "tag_edit")
            cache.mkdirs()
            if (cache.usableSpace < file.length() + SPACE_MARGIN) throw java.io.IOException("Not enough free space")
            JaudiotaggerWriter.writeViaCopy(
                cache,
                file.name,
                edit,
                read = { resolver.openInputStream(uri) ?: throw FileNotFoundException("Cannot open $uri") },
                openSink = { resolver.openOutputStream(uri, "wt") ?: throw FileNotFoundException("Cannot write $uri") },
            )
            batch.ok(i)
        } catch (t: Throwable) {
            batch.fail(i, t)
        }
    }

    private fun deleteDirect(batch: FileBatch, i: Int) {
        val f = File(batch.paths[i])
        if (!f.exists() || f.delete()) batch.ok(i) else batch.fail(i, FileOpResult.FAILED, "Cannot delete ${f.path}")
    }

    /**
     * Runs [then] on the IO thread once the user allowed [targets] (one dialog, skipped when empty); when declined,
     * every target is marked `declined` and the batch finishes.
     */
    private fun withConsent(
        targets: Map<Int, Uri>,
        batch: FileBatch,
        callback: (Result<List<Map<String, Any?>>>) -> Unit,
        intent: (List<Uri>) -> PendingIntent,
        then: () -> Unit,
    ) {
        if (targets.isEmpty()) return then()
        val pending = intent(targets.values.distinct())
        main.post {
            consent.request(pending) { r ->
                r.fold(
                    { allowed ->
                        if (allowed) {
                            background(callback, then)
                        } else {
                            targets.keys.forEach { batch.fail(it, FileOpResult.DECLINED, "Declined by the user") }
                            background(callback) { finish(batch, callback) }
                        }
                    },
                    { callback(Result.failure(it)) },
                )
            }
        }
    }

    private fun finish(batch: FileBatch, callback: (Result<List<Map<String, Any?>>>) -> Unit) {
        val ok = batch.okPaths()
        if (ok.isNotEmpty()) MediaScannerConnection.scanFile(context, ok.toTypedArray(), null, null)
        val wire = batch.toWire()
        main.post { callback(Result.success(wire)) }
    }

    private fun background(callback: (Result<List<Map<String, Any?>>>) -> Unit, block: () -> Unit) {
        io.execute {
            try {
                block()
            } catch (t: Throwable) {
                main.post { callback(Result.failure(t)) }
            }
        }
    }

    companion object {
        private const val SPACE_MARGIN = 8L * 1024 * 1024
    }
}
