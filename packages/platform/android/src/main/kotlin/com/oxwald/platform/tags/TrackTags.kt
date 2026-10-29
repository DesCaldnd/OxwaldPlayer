package com.oxwald.platform.tags

/** Where the tags of a file came from. */
enum class TagSource(val wire: String) { JAUDIOTAGGER("jaudiotagger"), RETRIEVER("retriever"), PATH("path") }

/** Tags of one file, as sent to Dart (`oxwald/tags` → `readTags`). Strings are never null (empty when absent). */
data class TrackTags(
    val title: String = "",
    val artist: String = "",
    val albumArtist: String = "",
    val album: String = "",
    val year: Int? = null,
    val genre: String = "",
    val trackNo: Int? = null,
    val discNo: Int? = null,
    val durationMs: Long = 0,
    /** kbit/s. */
    val bitrate: Int? = null,
    val sampleRate: Int? = null,
    val codec: String? = null,
    val hasEmbeddedCover: Boolean = false,
    val chapters: List<Chapter> = emptyList(),
    val drmProtected: Boolean = false,
    val lyrics: String? = null,
    val lyricsSynced: Boolean = false,
    /** ReplayGain in dB relative to −18 LUFS (Opus R128 converted) and linear peaks; null when untagged. */
    val rgTrackGain: Double? = null,
    val rgAlbumGain: Double? = null,
    val rgTrackPeak: Double? = null,
    val rgAlbumPeak: Double? = null,
    val source: TagSource = TagSource.PATH,
) {
    fun toWire(): Map<String, Any?> = mapOf(
        "title" to title,
        "artist" to artist,
        "albumArtist" to albumArtist,
        "album" to album,
        "year" to year,
        "genre" to genre,
        "trackNo" to trackNo,
        "discNo" to discNo,
        "durationMs" to durationMs,
        "bitrate" to bitrate,
        "sampleRate" to sampleRate,
        "codec" to codec,
        "hasEmbeddedCover" to hasEmbeddedCover,
        "chapters" to chapters.map { it.toWire() },
        "drmProtected" to drmProtected,
        "lyrics" to lyrics,
        "lyricsSynced" to lyricsSynced,
        "rgTrackGain" to rgTrackGain,
        "rgAlbumGain" to rgAlbumGain,
        "rgTrackPeak" to rgTrackPeak,
        "rgAlbumPeak" to rgAlbumPeak,
        "source" to source.wire,
    )

    /** These tags with the ReplayGain fields replaced by [rg]. */
    fun withReplayGain(rg: ReplayGainTags): TrackTags = copy(
        rgTrackGain = rg.trackGain, rgAlbumGain = rg.albumGain, rgTrackPeak = rg.trackPeak, rgAlbumPeak = rg.albumPeak,
    )

    /**
     * Completes these tags for [path] with the MP4 probe ([mp4] null when it did not run or failed): codec from the
     * sample entry (ALAC), DRM, chapters, and duration/sample rate when the tag reader had none. Without a usable probe
     * `.m4p` counts as protected.
     */
    fun finish(path: String, encoding: String?, mp4: Mp4Info?): TrackTags = copy(
        codec = FormatDetection.detectCodec(path, encoding ?: codec, mp4?.codec),
        drmProtected = drmProtected ||
            FormatDetection.isDrmProtected(path, mp4?.takeIf { it.audioTrackFound }?.drmProtected),
        chapters = mp4?.chapters?.takeIf { it.isNotEmpty() } ?: chapters,
        durationMs = if (durationMs > 0) durationMs else (mp4?.durationMs ?: 0),
        sampleRate = sampleRate ?: mp4?.sampleRate,
    )
}

/** Parsing helpers for raw tag values. */
object TagValues {
    private val leadingInt = Regex("""^\s*(\d{1,6})""")
    private val year = Regex("""(?<!\d)([12]\d{3})(?!\d)""")
    private val numericGenre = Regex("""^\(?(\d{1,3})\)?\s*(.*)$""")
    private val trackPrefix = Regex("""^\s*(?:(\d{1,2})[-.](\d{1,3})|(\d{1,3}))\s*(?:[-._)]\s*|\s+)(.+)$""")

    /** "3", "03/12", " 7 of 9" → 3/7; 0 and garbage → null. */
    fun parseNumber(raw: String?): Int? =
        raw?.let { leadingInt.find(it)?.groupValues?.get(1)?.toIntOrNull() }?.takeIf { it > 0 }

    /** "2001", "2001-05-03", "05/03/2001" → 2001. */
    fun parseYear(raw: String?): Int? = raw?.let { year.find(it)?.groupValues?.get(1)?.toIntOrNull() }

    fun clean(raw: String?): String = raw?.replace('\u0000', ' ')?.trim().orEmpty()

    /** MediaStore/ID3 placeholder for an absent value. */
    fun cleanArtist(raw: String?): String = clean(raw).let { if (it == "<unknown>") "" else it }

    /** ID3v1 numeric genres: "(17)", "17", "(17)Rock" → "Rock"; text is kept as is. */
    fun normalizeGenre(raw: String?): String {
        val g = clean(raw)
        val m = numericGenre.matchEntire(g) ?: return g
        val rest = m.groupValues[2].trim()
        if (rest.isNotEmpty() && g.startsWith("(")) return rest
        if (rest.isNotEmpty()) return g
        val index = m.groupValues[1].toInt()
        return ID3V1_GENRES.getOrNull(index) ?: g
    }

    /**
     * Last-resort tags from the path: "/Music/Album/03 - Song.ape" → title "Song", track 3; "1-03 Song" → disc 1,
     * track 3.
     */
    fun fromPath(path: String): TrackTags {
        val name = path.substringAfterLast('/')
        val stem = name.substringBeforeLast('.', name).ifEmpty { name }
        val m = trackPrefix.matchEntire(stem)
        if (m != null) {
            val (disc, discTrack, track, title) = m.destructured
            val t = if (track.isNotEmpty()) track.toInt() else discTrack.toInt()
            return TrackTags(
                title = title.trim(),
                trackNo = t.takeIf { it > 0 },
                discNo = disc.toIntOrNull()?.takeIf { it > 0 },
                codec = FormatDetection.codecForExtension(FormatDetection.extensionOf(path)),
            )
        }
        return TrackTags(title = stem, codec = FormatDetection.codecForExtension(FormatDetection.extensionOf(path)))
    }

    /** bit/s → kbit/s (MediaMetadataRetriever reports bit/s). */
    fun kbps(bitsPerSecond: Long?): Int? = bitsPerSecond?.takeIf { it > 0 }?.let { ((it + 500) / 1000).toInt() }

    private val ID3V1_GENRES = listOf(
        "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop", "Jazz", "Metal",
        "New Age", "Oldies", "Other", "Pop", "R&B", "Rap", "Reggae", "Rock", "Techno", "Industrial",
        "Alternative", "Ska", "Death Metal", "Pranks", "Soundtrack", "Euro-Techno", "Ambient", "Trip-Hop", "Vocal",
        "Jazz+Funk", "Fusion", "Trance", "Classical", "Instrumental", "Acid", "House", "Game", "Sound Clip",
        "Gospel", "Noise", "AlternRock", "Bass", "Soul", "Punk", "Space", "Meditative", "Instrumental Pop",
        "Instrumental Rock", "Ethnic", "Gothic", "Darkwave", "Techno-Industrial", "Electronic", "Pop-Folk",
        "Eurodance", "Dream", "Southern Rock", "Comedy", "Cult", "Gangsta", "Top 40", "Christian Rap", "Pop/Funk",
        "Jungle", "Native American", "Cabaret", "New Wave", "Psychadelic", "Rave", "Showtunes", "Trailer", "Lo-Fi",
        "Tribal", "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll", "Hard Rock",
    )
}
