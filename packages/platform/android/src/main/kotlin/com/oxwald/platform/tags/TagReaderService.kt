package com.oxwald.platform.tags

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.ThreadFactory
import java.util.concurrent.atomic.AtomicInteger

/**
 * Tag reading ([TagPipeline], with MediaMetadataRetriever as the fallback reader) and cover extraction on a background
 * pool. Results are delivered on the main thread.
 */
class TagReaderService(private val context: Context, threads: Int = defaultThreads()) {
    private val main = Handler(Looper.getMainLooper())
    private val pool: ExecutorService = Executors.newFixedThreadPool(threads, BackgroundThreads)

    /** Per-path outcome, in input order: `{path, tags}` or `{path, error}`. */
    fun readTags(paths: List<String>, callback: (List<Map<String, Any?>>) -> Unit) {
        if (paths.isEmpty()) return callback(emptyList())
        val out = arrayOfNulls<Map<String, Any?>>(paths.size)
        val left = AtomicInteger(paths.size)
        paths.forEachIndexed { i, path ->
            pool.execute {
                out[i] = try {
                    mapOf("path" to path, "tags" to read(path).toWire())
                } catch (t: Throwable) {
                    mapOf("path" to path, "error" to (t.message ?: t.javaClass.simpleName))
                }
                if (left.decrementAndGet() == 0) {
                    @Suppress("UNCHECKED_CAST")
                    val results = out.toList() as List<Map<String, Any?>>
                    main.post { callback(results) }
                }
            }
        }
    }

    /** Embedded cover → JPEG ≤ [maxPx] in the cache dir; callback gets its path, or null when there is no cover. */
    fun extractCover(path: String, maxPx: Int, callback: (Result<String?>) -> Unit) {
        pool.execute {
            val r = runCatching { cover(path, maxPx) }
            main.post { callback(r) }
        }
    }

    /** Deletes cached covers. */
    fun clearCoverCache(callback: (Int) -> Unit) {
        pool.execute {
            val n = coverDir().listFiles()?.count { it.delete() } ?: 0
            main.post { callback(n) }
        }
    }

    fun dispose() {
        pool.shutdownNow()
    }

    /** Throws only when the file does not exist / is unreadable. */
    fun read(path: String): TrackTags = TagPipeline.read(path, ::readRetriever)

    /** (tags, mime type). */
    private fun readRetriever(path: String): Pair<TrackTags, String?> {
        val mmr = MediaMetadataRetriever()
        try {
            mmr.setDataSource(path)
            fun meta(key: Int): String? = mmr.extractMetadata(key)?.takeIf { it.isNotBlank() }
            val duration = meta(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val title = meta(MediaMetadataRetriever.METADATA_KEY_TITLE)
            val artist = meta(MediaMetadataRetriever.METADATA_KEY_ARTIST)
            val album = meta(MediaMetadataRetriever.METADATA_KEY_ALBUM)
            if (duration <= 0 && title == null && artist == null && album == null) {
                throw IllegalStateException("MediaMetadataRetriever returned nothing")
            }
            val sampleRate = if (Build.VERSION.SDK_INT >= 31) {
                meta(MediaMetadataRetriever.METADATA_KEY_SAMPLERATE)?.toIntOrNull()
            } else {
                null
            }
            val fromPath = TagValues.fromPath(path)
            val tags = TrackTags(
                title = TagValues.clean(title),
                artist = TagValues.cleanArtist(artist),
                albumArtist = TagValues.cleanArtist(meta(MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST)),
                album = TagValues.clean(album),
                year = TagValues.parseYear(meta(MediaMetadataRetriever.METADATA_KEY_YEAR)),
                genre = TagValues.normalizeGenre(meta(MediaMetadataRetriever.METADATA_KEY_GENRE)),
                trackNo = TagValues.parseNumber(meta(MediaMetadataRetriever.METADATA_KEY_CD_TRACK_NUMBER))
                    ?: fromPath.trackNo,
                discNo = TagValues.parseNumber(meta(MediaMetadataRetriever.METADATA_KEY_DISC_NUMBER)),
                durationMs = duration,
                bitrate = TagValues.kbps(meta(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.toLongOrNull()),
                sampleRate = sampleRate?.takeIf { it > 0 },
                hasEmbeddedCover = runCatching { mmr.embeddedPicture != null }.getOrDefault(false),
                source = TagSource.RETRIEVER,
            )
            return tags to meta(MediaMetadataRetriever.METADATA_KEY_MIMETYPE)
        } finally {
            runCatching { mmr.release() }
        }
    }

    private fun coverDir(): File = File(context.cacheDir, "covers").apply { mkdirs() }

    private fun cover(path: String, maxPx: Int): String? {
        val file = File(path)
        if (!file.isFile) throw java.io.FileNotFoundException("Not a file: $path")
        val target = File(coverDir(), CoverSizing.cacheName(path, file.length(), file.lastModified(), maxPx))
        if (target.isFile && target.length() > 0) return target.path
        val bytes = embeddedPicture(file) ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val opts = BitmapFactory.Options().apply {
            inSampleSize = CoverSizing.sampleSize(bounds.outWidth, bounds.outHeight, maxPx)
        }
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts) ?: return null
        val (w, h) = CoverSizing.targetSize(decoded.width, decoded.height, maxPx)
        val scaled = if (w == decoded.width && h == decoded.height) {
            decoded
        } else {
            Bitmap.createScaledBitmap(decoded, w, h, true)
        }
        val tmp = File(target.path + ".tmp")
        try {
            FileOutputStream(tmp).use { scaled.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, it) }
            if (!tmp.renameTo(target)) throw java.io.IOException("Cannot write ${target.path}")
        } finally {
            tmp.delete()
            if (scaled !== decoded) scaled.recycle()
            decoded.recycle()
        }
        return target.path
    }

    private fun embeddedPicture(file: File): ByteArray? {
        if (FormatDetection.isJaudiotaggerFormat(file.path)) {
            JaudiotaggerReader.artwork(file)?.let { return it }
        }
        val mmr = MediaMetadataRetriever()
        return try {
            mmr.setDataSource(file.path)
            mmr.embeddedPicture
        } catch (_: Exception) {
            null
        } finally {
            runCatching { mmr.release() }
        }
    }

    private object BackgroundThreads : ThreadFactory {
        private val n = AtomicInteger()

        override fun newThread(r: Runnable) = Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
            r.run()
        }, "oxwald-tags-${n.incrementAndGet()}").apply { isDaemon = true }
    }

    companion object {
        private const val JPEG_QUALITY = 88

        fun defaultThreads() = Runtime.getRuntime().availableProcessors().coerceIn(1, 4)
    }
}
