package com.oxwald.platform.tags

import java.io.ByteArrayOutputStream

/** Hand-built ISO-BMFF bytes for parser tests. */
object Mp4Builder {
    fun u8(v: Int) = byteArrayOf(v.toByte())

    fun u16(v: Int) = byteArrayOf((v shr 8).toByte(), v.toByte())

    fun u32(v: Long) = byteArrayOf((v shr 24).toByte(), (v shr 16).toByte(), (v shr 8).toByte(), v.toByte())

    fun u64(v: Long) = u32(v ushr 32) + u32(v and 0xFFFFFFFFL)

    fun cat(vararg parts: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        parts.forEach { out.write(it) }
        return out.toByteArray()
    }

    fun box(type: String, vararg payload: ByteArray): ByteArray {
        val body = cat(*payload)
        return cat(u32(8L + body.size), type.toByteArray(Charsets.ISO_8859_1), body)
    }

    /** Box with a 64-bit (`size == 1`) header. */
    fun largeBox(type: String, vararg payload: ByteArray): ByteArray {
        val body = cat(*payload)
        return cat(u32(1), type.toByteArray(Charsets.ISO_8859_1), u64(16L + body.size), body)
    }

    fun fullBox(type: String, version: Int, vararg payload: ByteArray) = box(type, u8(version), ByteArray(3), *payload)

    fun mvhd(timescale: Long, duration: Long, version: Int = 0) = if (version == 1) {
        fullBox("mvhd", 1, u64(0), u64(0), u32(timescale), u64(duration), ByteArray(80))
    } else {
        fullBox("mvhd", 0, u32(0), u32(0), u32(timescale), u32(duration), ByteArray(80))
    }

    fun mdhd(timescale: Long, duration: Long, version: Int = 0) = if (version == 1) {
        fullBox("mdhd", 1, u64(0), u64(0), u32(timescale), u64(duration), ByteArray(4))
    } else {
        fullBox("mdhd", 0, u32(0), u32(0), u32(timescale), u32(duration), ByteArray(4))
    }

    fun tkhd(trackId: Long, version: Int = 0) = if (version == 1) {
        fullBox("tkhd", 1, u64(0), u64(0), u32(trackId), ByteArray(64))
    } else {
        fullBox("tkhd", 0, u32(0), u32(0), u32(trackId), ByteArray(64))
    }

    fun hdlr(handler: String) =
        fullBox("hdlr", 0, u32(0), handler.toByteArray(Charsets.ISO_8859_1), ByteArray(12), u8(0))

    /** Sound sample entry (v0) with [rate] Hz and optional child boxes. */
    fun audioEntry(type: String, rate: Int, vararg children: ByteArray) = box(
        type,
        ByteArray(6), u16(1), // reserved, data_reference_index
        ByteArray(8), // version, revision, vendor
        u16(2), u16(16), u16(0), u16(0), // channels, bits, compression, packet
        u32(rate.toLong() shl 16),
        *children,
    )

    fun stsd(vararg entries: ByteArray) = fullBox("stsd", 0, u32(entries.size.toLong()), *entries)

    fun sinf(originalFormat: String, scheme: String) = box(
        "sinf",
        box("frma", originalFormat.toByteArray(Charsets.ISO_8859_1)),
        fullBox("schm", 0, scheme.toByteArray(Charsets.ISO_8859_1), u32(0)),
    )

    fun trak(trackId: Long, handler: String, timescale: Long, stbl: ByteArray, vararg extra: ByteArray) = box(
        "trak",
        tkhd(trackId),
        *extra,
        box("mdia", mdhd(timescale, 0), hdlr(handler), box("minf", stbl)),
    )

    fun chapRef(vararg ids: Long) = box("tref", box("chap", *ids.map { u32(it) }.toTypedArray()))

    fun chpl(version: Int, chapters: List<Pair<String, Long>>): ByteArray {
        val entries = chapters.map { (title, start100ns) ->
            val t = title.toByteArray(Charsets.UTF_8)
            cat(u64(start100ns), u8(t.size), t)
        }
        val reserved = if (version > 0) u32(0) else ByteArray(0)
        return fullBox("chpl", version, reserved, u8(chapters.size), *entries.toTypedArray())
    }

    /** Text sample: u16 length + bytes. */
    fun textSample(title: String, utf16: Boolean = false): ByteArray {
        val t = if (utf16) byteArrayOf(0xFE.toByte(), 0xFF.toByte()) + title.toByteArray(Charsets.UTF_16BE)
        else title.toByteArray(Charsets.UTF_8)
        return cat(u16(t.size), t, box("encd", u32(0x100)))
    }
}
