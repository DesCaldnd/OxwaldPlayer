package com.oxwald.platform.tags

import java.util.Locale

/** Codec/format detection and DRM rules (pure; see `AudioFormats` in the library package for the decoder tables). */
object FormatDetection {
    /** ISO-BMFF containers: run [Mp4Parser] for codec (ALAC), DRM and chapters. */
    val mp4Extensions = setOf("m4a", "m4b", "m4p", "mp4", "m4v", "3gp")

    /** Extensions JAudioTagger 3.0.1 reads (SupportedFileFormat); others go straight to MediaMetadataRetriever. */
    val jaudiotaggerExtensions = setOf(
        "ogg", "oga", "mp3", "flac", "mp4", "m4a", "m4p", "m4b", "wma", "wav", "ra", "rm", "aif", "aiff", "aifc",
        "dsf", "dff",
    )

    fun extensionOf(path: String): String {
        val name = path.substringAfterLast('/')
        val dot = name.lastIndexOf('.')
        return if (dot <= 0 || dot == name.length - 1) "" else name.substring(dot + 1).lowercase(Locale.ROOT)
    }

    fun isMp4Container(path: String) = extensionOf(path) in mp4Extensions

    fun isJaudiotaggerFormat(path: String) = extensionOf(path) in jaudiotaggerExtensions

    /** Codec implied by the extension alone (null for generic containers such as mka). */
    fun codecForExtension(ext: String): String? = when (ext.lowercase(Locale.ROOT)) {
        "mp3" -> "mp3"
        "mp2" -> "mp2"
        "flac" -> "flac"
        "ogg", "oga" -> "vorbis"
        "opus" -> "opus"
        "m4a", "m4b", "m4p", "mp4", "aac", "3gp" -> "aac"
        "wav" -> "pcm"
        "aif", "aiff", "aifc" -> "pcm"
        "ape" -> "ape"
        "wv" -> "wavpack"
        "tta" -> "tta"
        "mpc" -> "mpc"
        "ac3" -> "ac3"
        "eac3" -> "eac3"
        "dts" -> "dts"
        "dsf", "dff" -> "dsd"
        "wma" -> "wma"
        "amr" -> "amr"
        else -> null
    }

    /**
     * Normalises JAudioTagger's `AudioHeader.encodingType` / `format` (e.g. "ALAC", "AAC", "FLAC 16 bits",
     * "Ogg Vorbis v1", "MPEG-1 Layer 3", "ASF (audio): 0x0161 (Windows Media Audio (ver 7,8,9))") or a MIME type
     * ("audio/x-ape") to a codec name.
     */
    fun codecForEncoding(encoding: String?): String? {
        val e = encoding?.lowercase(Locale.ROOT)?.trim().orEmpty()
        if (e.isEmpty()) return null
        return when {
            "alac" in e || "apple lossless" in e -> "alac"
            "flac" in e -> "flac"
            "opus" in e -> "opus"
            "vorbis" in e -> "vorbis"
            "layer 3" in e || "layer iii" in e || e == "mp3" || e == "audio/mpeg" -> "mp3"
            "layer 2" in e || "layer ii" in e -> "mp2"
            "aac" in e || e == "audio/mp4" || e == "audio/mp4a-latm" -> "aac"
            "wma" in e || "windows media" in e -> "wma"
            "ape" in e || "monkey" in e -> "ape"
            "wavpack" in e -> "wavpack"
            "dsd" in e || "dsf" in e || "dff" in e -> "dsd"
            "e-ac-3" in e || "eac3" in e -> "eac3"
            "ac-3" in e || "ac3" in e -> "ac3"
            "dts" in e -> "dts"
            "tta" in e -> "tta"
            "musepack" in e || "mpc" in e -> "mpc"
            "amr" in e -> "amr"
            "wav" in e || "pcm" in e || "aif" in e -> "pcm"
            else -> null
        }
    }

    /** Container probe (MP4 sample entry) > tag reader encoding > extension. */
    fun detectCodec(path: String, encoding: String?, mp4Codec: String?): String? =
        mp4Codec ?: codecForEncoding(encoding) ?: codecForExtension(extensionOf(path))

    /**
     * DRM: the MP4 probe found a protected sample entry; when the probe could not run (null), `.m4p` (iTunes FairPlay)
     * is assumed protected.
     */
    fun isDrmProtected(path: String, mp4Drm: Boolean?): Boolean = mp4Drm ?: (extensionOf(path) == "m4p")
}
