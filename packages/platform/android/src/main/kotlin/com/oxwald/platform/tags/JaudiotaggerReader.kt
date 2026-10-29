package com.oxwald.platform.tags

import org.jaudiotagger.audio.AudioFile
import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.audio.mp3.MP3File
import org.jaudiotagger.tag.FieldKey
import org.jaudiotagger.tag.Tag
import org.jaudiotagger.tag.TagOptionSingleton
import org.jaudiotagger.tag.id3.AbstractID3v2Frame
import org.jaudiotagger.tag.mp4.Mp4Tag
import org.jaudiotagger.tag.id3.framebody.FrameBodySYLT
import org.jaudiotagger.tag.id3.framebody.FrameBodyTXXX
import java.io.File
import java.util.Locale
import java.util.logging.Level
import java.util.logging.Logger

/** JAudioTagger adapter (plain JVM, no Android APIs: unit-tested against real files in `src/test/resources`). */
object JaudiotaggerReader {
    init {
        // Selects AndroidArtwork/AndroidImageHandler instead of the AWT/ImageIO ones.
        TagOptionSingleton.getInstance().isAndroid = true
        Logger.getLogger("org.jaudiotagger").level = Level.OFF
    }

    /** (tags, encoding type). */
    fun read(file: File): Pair<TrackTags, String?> {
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
                "TXXX" -> (af as? MP3File)?.let { userTextLyrics(it) }
                "USLT", "©lyr" -> field(FieldKey.LYRICS)
                else -> raw(key)
            }
        }
        val lyrics = Lyrics.select(ext, lyricFields)
        val rg = ReplayGain.select(replayGainFields(af, tag))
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
            rgTrackGain = rg.trackGain,
            rgAlbumGain = rg.albumGain,
            rgTrackPeak = rg.trackPeak,
            rgAlbumPeak = rg.albumPeak,
            source = TagSource.JAUDIOTAGGER,
        )
        return tags to (header?.encodingType ?: header?.format)
    }

    /**
     * Raw ReplayGain values: ID3 `TXXX` descriptions, else the format's native names (Vorbis comment names; MP4
     * freeform atoms `----:com.apple.iTunes:replaygain_*`, written with either case by taggers).
     */
    private fun replayGainFields(af: AudioFile, tag: Tag?): Map<String, String?> {
        val out = HashMap<String, String?>()
        (af as? MP3File)?.let { out.putAll(userTextFields(it)) }
        if (tag == null) return out
        for (key in ReplayGain.keys) {
            if (out[key] != null) continue
            val candidates = if (tag is Mp4Tag) {
                listOf(key.lowercase(Locale.ROOT), key).map { "----:com.apple.iTunes:$it" }
            } else {
                listOf(key)
            }
            out[key] = candidates.firstNotNullOfOrNull { id ->
                runCatching { tag.getFirst(id) }.getOrNull()?.takeIf { it.isNotBlank() }
            }
        }
        return out
    }

    /** ID3 `TXXX` frames as description → text. */
    private fun userTextFields(mp3: MP3File): Map<String, String?> {
        val tag = mp3.iD3v2Tag ?: return emptyMap()
        val frames = listOf("TXXX", "TXX").flatMap { id -> runCatching { tag.getFrame(id) }.getOrNull().orEmpty() }
        val out = HashMap<String, String?>()
        for (f in frames) {
            val body = (f as? AbstractID3v2Frame)?.body as? FrameBodyTXXX ?: continue
            out.putIfAbsent(body.description.uppercase(Locale.ROOT), body.firstTextValue)
        }
        return out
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

    /** ffmpeg writes `-metadata lyrics=…` as `TXXX:USLT` / `TXXX:LYRICS`, not as a USLT frame. */
    private fun userTextLyrics(mp3: MP3File): String? {
        val tag = mp3.iD3v2Tag ?: return null
        val frames = listOf("TXXX", "TXX").flatMap { id -> runCatching { tag.getFrame(id) }.getOrNull().orEmpty() }
        return frames.firstNotNullOfOrNull { f ->
            val body = (f as? AbstractID3v2Frame)?.body as? FrameBodyTXXX
            body?.takeIf { it.description.uppercase(Locale.ROOT) in Lyrics.userTextDescriptions }?.firstTextValue
        }
    }

    /** First embedded picture, or null. */
    fun artwork(file: File): ByteArray? =
        runCatching { AudioFileIO.read(file).tag?.firstArtwork?.binaryData }.getOrNull()?.takeIf { it.isNotEmpty() }
}
