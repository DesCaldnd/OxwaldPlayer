package com.oxwald.platform.tags

import java.io.File
import java.io.FileNotFoundException
import java.io.RandomAccessFile

/**
 * Reads one file: JAudioTagger (formats it supports) → [fallback] (MediaMetadataRetriever on device) → path-derived
 * tags; MP4 containers additionally go through [Mp4Parser] for codec (ALAC), DRM and chapters. Plain JVM.
 */
object TagPipeline {
    /** Throws only when [path] is not a readable file. */
    fun read(path: String, fallback: (String) -> Pair<TrackTags, String?>): TrackTags {
        val file = File(path)
        if (!file.isFile) throw FileNotFoundException("Not a file: $path")
        if (!file.canRead()) throw SecurityException("Not readable: $path")
        val mp4 = if (FormatDetection.isMp4Container(path)) probeMp4(file) else null
        val primary = if (FormatDetection.isJaudiotaggerFormat(path)) {
            runCatching { JaudiotaggerReader.read(file) }.getOrNull()
        } else {
            null
        }
        val (base, encoding) = primary
            ?: runCatching { fallback(path) }.getOrNull()
            ?: (TagValues.fromPath(path) to null)
        return base.finish(path, encoding, mp4)
    }

    fun probeMp4(file: File): Mp4Info? = runCatching {
        RandomAccessFile(file, "r").use { Mp4Parser(FileByteSource(it)).parse() }
    }.getOrNull()
}
