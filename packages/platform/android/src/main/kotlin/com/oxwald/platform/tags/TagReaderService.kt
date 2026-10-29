package com.oxwald.platform.tags

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import org.jaudiotagger.audio.AudioFile
import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.audio.mp3.MP3File
import org.jaudiotagger.tag.FieldKey
import org.jaudiotagger.tag.Tag
import org.jaudiotagger.tag.TagOptionSingleton
import org.jaudiotagger.tag.id3.AbstractID3v2Frame
import org.jaudiotagger.tag.id3.framebody.FrameBodySYLT
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.ThreadFactory
import java.util.concurrent.atomic.AtomicInteger
import java.util.logging.Level
import java.util.logging.Logger

/**
 * Tag reading on a background pool: JAudioTagger → MediaMetadataRetriever → path-derived tags, plus the MP4 probe
 * ([Mp4Parser]) for codec/DRM/chapters. Results are delivered on the main thread.
 */
class TagReaderService(private val context: Context, threads: Int = defaultThreads()) {
    private val main = Handler(Looper.getMainLooper())
    private val pool: ExecutorService = Executors.newFixedThreadPool(threads, BackgroundThreads)

    init {
        TagOptionSingleton.getInstance().isAndroid = true
        Logger.getLogger("org.jaudiotagger").level = Level.OFF
    }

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
    fun read(path: String): TrackTags {
        val file = File(path)
        if (!file.isFile) throw java.io.FileNotFoundException("Not a file: $path")
        if (!file.canRead()) throw SecurityException("Not readable: $path")
        val mp4 = if (FormatDetection.isMp4Container(path)) probeMp4(file) else null
        val primary = if (FormatDetection.isJaudiotaggerFormat(path)) {
            runCatching { readJaudiotagger(file) }.getOrNull()
        } else {
            null
        }
        val (base, encoding) = primary
            ?: runCatching { readRetriever(path) }.getOrNull()
            ?: (TagValues.fromPath(path) to null)
        return base.finish(path, encoding, mp4)
    }

    private fun probeMp4(file: File): Mp4Info? = runCatching {
        RandomAccessFile(file, "r").use { Mp4Parser(FileByteSource(it)).parse() }
    }.getOrNull()

    /** (tags, encoding type). */
    private fun readJaudiotagger(file: File): Pair<TrackTags, String?> {
        val af: AudioFile = AudioFileIO.read(file)
        val header = af.audioHeader
        val tag: Tag? = af.tag
        fun field(key: FieldKey): String = tag?.let { t -> runCatching { t.getFirst(key) }.getOrNull() }.orEmpty()
        fun raw(id: String): String? = tag?.let { t -> runCatching { t.getFirst(id) }.getOrNull() }

        val ext = FormatDetection.extensionOf(file.path)
        val lyricFields = HashMap<String, String?>()
        for (key in Lyrics.fieldsFor(ext)) {
            lyricFields[key] = when (key) {
                "SYLT" -> (af as? MP3File)?.let { syncedLyrics(it) }
                "USLT", "©lyr" -> field(FieldKey.LYRICS)
                else -> raw(key)
            }
        }
        val lyrics = Lyrics.select(ext, lyricFields)
        val hasCover = tag?.let { t -> runCatching { t.artworkList.isNotEmpty() }.getOrDefault(false) } ?: false
        val durationMs = header?.let { h ->
            val precise = runCatching { h.preciseTrackLength }.getOrDefault(0.0)
            if (precise > 0) Math.round(precise * 1000) else h.trackLength * 1000L
        } ?: 0L
        val tags = TrackTags(
            title = TagValues.clean(field(FieldKey.TITLE)),
            artist = TagValues.cleanArtist(field(FieldKey.ARTIST)),
            albumArtist = TagValues.cleanArtist(field(FieldKey.ALBUM_ARTIST)),
            album = TagValues.clean(field(FieldKey.ALBUM)),
            year = TagValues.parseYear(field(FieldKey.YEAR)),
            genre = TagValues.normalizeGenre(field(FieldKey.GENRE)),
            trackNo = TagValues.parseNumber(field(FieldKey.TRACK)),
            discNo = TagValues.parseNumber(field(FieldKey.DISC_NO)),
            durationMs = durationMs,
            bitrate = header?.let { runCatching { it.bitRateAsNumber }.getOrNull() }?.takeIf { it > 0 }?.toInt(),
            sampleRate = header?.let { runCatching { it.sampleRateAsNumber }.getOrNull() }?.takeIf { it > 0 },
            hasEmbeddedCover = hasCover,
            lyrics = lyrics?.text,
            lyricsSynced = lyrics?.synced ?: false,
            source = TagSource.JAUDIOTAGGER,
        )
        return tags to (header?.encodingType ?: header?.format)
    }

    private fun syncedLyrics(mp3: MP3File): String? {
        val tag = mp3.iD3v2Tag ?: return null
        val frames = listOf("SYLT", "SLT").flatMap { id -> runCatching { tag.getFrame(id) }.getOrNull().orEmpty() }
        for (f in frames) {
            val body = (f as? AbstractID3v2Frame)?.body as? FrameBodySYLT ?: continue
            val data = body.lyrics ?: continue
            Lyrics.syltToLrc(body.textEncoding.toInt(), body.timeStampFormat, data)?.let { return it }
        }
        return null
    }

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
        val scaled = if (w == decoded.width && h == decoded.height) decoded else Bitmap.createScaledBitmap(decoded, w, h, true)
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
            runCatching { AudioFileIO.read(file).tag?.firstArtwork?.binaryData }.getOrNull()
                ?.takeIf { it.isNotEmpty() }?.let { return it }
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
