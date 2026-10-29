package com.oxwald.platform.tags

import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.audio.exceptions.CannotReadException
import org.jaudiotagger.tag.FieldKey
import org.jaudiotagger.tag.images.AndroidArtwork
import org.jaudiotagger.tag.reference.PictureTypes
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/**
 * Writes a [TagEdit] with JAudioTagger (plain JVM: unit-tested against copies of `src/test/resources/tags`). Formats
 * JAudioTagger can write: MP3 (ID3v2), FLAC, Ogg Vorbis, MP4/M4A/M4B, WMA, WAV, AIFF, DSF.
 */
object JaudiotaggerWriter {
    init {
        JaudiotaggerReader // same TagOptionSingleton setup (Android artwork, logging off)
    }

    private val keys = mapOf(
        TagField.TITLE to FieldKey.TITLE,
        TagField.ARTIST to FieldKey.ARTIST,
        TagField.ALBUM_ARTIST to FieldKey.ALBUM_ARTIST,
        TagField.ALBUM to FieldKey.ALBUM,
        TagField.YEAR to FieldKey.YEAR,
        TagField.GENRE to FieldKey.GENRE,
        TagField.TRACK_NO to FieldKey.TRACK,
        TagField.DISC_NO to FieldKey.DISC_NO,
    )

    /** Edits [file] in place. JAudioTagger may create a temp file next to it (hence the cache copy on API 30+). */
    fun write(file: File, edit: TagEdit) {
        if (!file.isFile) throw FileNotFoundException("Not a file: ${file.path}")
        if (!FormatDetection.isJaudiotaggerFormat(file.path)) {
            throw UnsupportedOperationException("Tag writing is not supported for ${file.name}")
        }
        if (edit.isEmpty) return
        val af = try {
            AudioFileIO.read(file)
        } catch (e: CannotReadException) {
            throw UnsupportedOperationException("Cannot parse ${file.name}: ${e.message}")
        }
        val tag = af.tagOrCreateAndSetDefault
        for ((field, value) in edit.fields) {
            val key = keys.getValue(field)
            if (value == null) {
                runCatching { tag.deleteField(key) }
            } else {
                tag.setField(key, value)
            }
        }
        when (val c = edit.cover) {
            CoverChange.Keep -> Unit
            CoverChange.Remove -> tag.deleteArtworkField()
            is CoverChange.Set -> {
                val art = CoverArtwork(c.bytes)
                tag.deleteArtworkField()
                tag.setField(art)
            }
        }
        af.commit()
    }

    /**
     * The API 30+ path: [read] the original into `cacheDir/<name>`, edit the copy, check it still parses, then stream
     * it into [openSink] (the content URI opened with "wt"). The sink is only opened after the copy was written and
     * verified, so a failing JAudioTagger write never touches the original. The cache copy is deleted afterwards.
     */
    fun writeViaCopy(
        cacheDir: File,
        displayName: String,
        edit: TagEdit,
        read: () -> InputStream,
        openSink: () -> OutputStream,
    ) {
        cacheDir.mkdirs()
        val copy = File.createTempFile("edit_", "_" + safeName(displayName), cacheDir)
        try {
            read().use { input -> copy.outputStream().use { input.copyTo(it) } }
            write(copy, edit)
            try {
                AudioFileIO.read(copy)
            } catch (e: Exception) {
                throw IOException("Edited copy does not parse, original left untouched: ${e.message}", e)
            }
            val written = openSink().use { out -> copy.inputStream().use { it.copyTo(out) } }
            if (written != copy.length()) throw IOException("Short write-back: $written of ${copy.length()} bytes")
        } finally {
            copy.delete()
        }
    }

    /** Keeps the extension (JAudioTagger picks the format from it) and drops path separators. */
    fun safeName(displayName: String): String =
        displayName.substringAfterLast('/').replace(Regex("[^A-Za-z0-9._-]"), "_").ifEmpty { "file" }

    /**
     * JPEG / PNG pixel size from the header (FLAC/Vorbis pictures store it), (0, 0) when unknown. Pure, so the stock
     * `AndroidArtwork.setImageFromData` (which throws: it would need android.graphics) is never needed.
     */
    fun imageSize(b: ByteArray): Pair<Int, Int> {
        fun u8(i: Int) = b[i].toInt() and 0xFF
        fun u16(i: Int) = (u8(i) shl 8) or u8(i + 1)
        if (b.size >= 24 && u8(0) == 0x89 && b[1] == 'P'.code.toByte()) {
            return ((u16(16) shl 16) or u16(18)) to ((u16(20) shl 16) or u16(22))
        }
        if (b.size >= 4 && u8(0) == 0xFF && u8(1) == 0xD8) {
            var i = 2
            while (i + 9 < b.size) {
                if (u8(i) != 0xFF) return 0 to 0
                val marker = u8(i + 1)
                if (marker == 0xFF) {
                    i++
                    continue
                }
                val sof = marker in 0xC0..0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC
                if (sof) return u16(i + 7) to u16(i + 5)
                i += 2 + u16(i + 2)
            }
        }
        return 0 to 0
    }

    /** Front cover from raw bytes; dimensions come from [imageSize] instead of decoding the image. */
    private class CoverArtwork(bytes: ByteArray) : AndroidArtwork() {
        init {
            binaryData = bytes
            mimeType = imageMime(bytes)
            pictureType = PictureTypes.DEFAULT_ID
            description = ""
            val (w, h) = imageSize(bytes)
            width = w
            height = h
        }

        override fun setImageFromData(): Boolean = true
    }

    fun imageMime(bytes: ByteArray): String = when {
        bytes.size >= 8 && bytes[0] == 0x89.toByte() && bytes[1] == 'P'.code.toByte() -> "image/png"
        bytes.size >= 12 && bytes[8] == 'W'.code.toByte() && bytes[9] == 'E'.code.toByte() -> "image/webp"
        bytes.size >= 3 && bytes[0] == 'G'.code.toByte() && bytes[1] == 'I'.code.toByte() -> "image/gif"
        else -> "image/jpeg"
    }
}
