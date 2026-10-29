package com.oxwald.platform.tags

import java.security.MessageDigest

/** Size math and cache naming for extracted covers (pure). */
object CoverSizing {
    const val DEFAULT_MAX_PX = 512

    /** Largest power-of-two `inSampleSize` that keeps both sides ≥ [maxPx] (so a final scale only shrinks). */
    fun sampleSize(width: Int, height: Int, maxPx: Int): Int {
        if (width <= 0 || height <= 0 || maxPx <= 0) return 1
        var sample = 1
        while (width / (sample * 2) >= maxPx && height / (sample * 2) >= maxPx) sample *= 2
        return sample
    }

    /** Output size with the longer side ≤ [maxPx], aspect kept, never upscaled. */
    fun targetSize(width: Int, height: Int, maxPx: Int): Pair<Int, Int> {
        val longer = maxOf(width, height)
        if (longer <= maxPx || longer <= 0) return width to height
        val scale = maxPx.toDouble() / longer
        return maxOf(1, Math.round(width * scale).toInt()) to maxOf(1, Math.round(height * scale).toInt())
    }

    /** Cache file name, keyed by path, file size, mtime and the requested size (a changed file gets a new name). */
    fun cacheName(path: String, size: Long, mtimeMs: Long, maxPx: Int): String {
        val digest = MessageDigest.getInstance("SHA-1").digest("$path|$size|$mtimeMs|$maxPx".toByteArray())
        return digest.joinToString("") { "%02x".format(it.toInt() and 0xFF) } + ".jpg"
    }
}
