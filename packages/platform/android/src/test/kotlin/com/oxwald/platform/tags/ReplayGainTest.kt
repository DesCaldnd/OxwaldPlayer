package com.oxwald.platform.tags

import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.tag.id3.ID3v24Frame
import org.jaudiotagger.tag.id3.ID3v24Tag
import org.jaudiotagger.tag.id3.framebody.FrameBodyTXXX
import org.jaudiotagger.tag.mp4.Mp4Tag
import org.jaudiotagger.tag.mp4.field.Mp4TagReverseDnsField
import org.jaudiotagger.tag.vorbiscomment.VorbisCommentTag
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayOutputStream
import java.io.File

class ReplayGainTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val noFallback: (String) -> Pair<TrackTags, String?> = { error("fallback must not run") }

    private fun copy(name: String) = File(javaClass.getResource("/tags/$name")!!.toURI()).copyTo(File(tmp.root, name))

    private fun read(f: File) = TagPipeline.read(f.path, noFallback)

    private val all = mapOf(
        "REPLAYGAIN_TRACK_GAIN" to "-6.50 dB",
        "REPLAYGAIN_ALBUM_GAIN" to "+2.25 dB",
        "REPLAYGAIN_TRACK_PEAK" to "0.988",
        "REPLAYGAIN_ALBUM_PEAK" to "1.000000",
    )

    private fun assertAll(t: TrackTags) {
        assertEquals(-6.5, t.rgTrackGain!!, 1e-9)
        assertEquals(2.25, t.rgAlbumGain!!, 1e-9)
        assertEquals(0.988, t.rgTrackPeak!!, 1e-9)
        assertEquals(1.0, t.rgAlbumPeak!!, 1e-9)
    }

    @Test
    fun parsing() {
        assertEquals(-6.5, ReplayGain.parseGain("-6.50 dB")!!, 1e-9)
        assertEquals(3.2, ReplayGain.parseGain("+3.2dB")!!, 1e-9)
        assertEquals(-1.5, ReplayGain.parseGain("−1,5 dB")!!, 1e-9)
        assertEquals(4.0, ReplayGain.parseGain(" 4 ")!!, 1e-9)
        assertEquals(0.5, ReplayGain.parseGain(".5")!!, 1e-9)
        assertNull(ReplayGain.parseGain("loud"))
        assertNull(ReplayGain.parseGain(null))
        assertNull(ReplayGain.parseGain("500 dB"))
        assertEquals(0.97, ReplayGain.parsePeak("0.97")!!, 1e-9)
        assertNull(ReplayGain.parsePeak("0"))
        assertNull(ReplayGain.parsePeak("-1"))
        assertNull(ReplayGain.parsePeak(null))
    }

    @Test
    fun r128ConvertsToReplayGainReference() {
        // −3 dB relative to −23 LUFS is +2 dB relative to −18 LUFS.
        assertEquals(2.0, ReplayGain.parseR128("-768")!!, 1e-9)
        assertEquals(5.0, ReplayGain.parseR128("0")!!, 1e-9)
        assertEquals(5.5, ReplayGain.parseR128(" 128 ")!!, 1e-9)
        assertNull(ReplayGain.parseR128("-6 dB"))
        assertNull(ReplayGain.parseR128(null))
        assertNull(ReplayGain.parseR128("99999999"))
    }

    @Test
    fun selectPrefersReplayGainOverR128AndIgnoresCase() {
        val rg = ReplayGain.select(
            mapOf(
                "replaygain_track_gain" to "-4 dB",
                "R128_TRACK_GAIN" to "0",
                "R128_ALBUM_GAIN" to "-256",
                "ReplayGain_Track_Peak" to "0.5",
            ),
        )
        assertEquals(-4.0, rg.trackGain!!, 1e-9)
        assertEquals(4.0, rg.albumGain!!, 1e-9)
        assertEquals(0.5, rg.trackPeak!!, 1e-9)
        assertNull(rg.albumPeak)
        assertTrue(ReplayGain.select(emptyMap()).isEmpty)
        assertTrue(ReplayGain.select(mapOf("REPLAYGAIN_TRACK_GAIN" to null)).isEmpty)
    }

    @Test
    fun mp3Txxx() {
        val f = copy("tagged.mp3")
        assertTrue(read(f).rgTrackGain == null)
        val audio = AudioFileIO.read(f)
        val tag = audio.tagOrCreateAndSetDefault as org.jaudiotagger.tag.id3.AbstractID3v2Tag
        for ((k, v) in all) {
            val frame = ID3v24Frame("TXXX")
            frame.body = FrameBodyTXXX().apply {
                description = k.lowercase()
                text = v
            }
            tag.addField(frame)
        }
        audio.commit()
        assertAll(read(f))
        assertEquals("Song Title", read(f).title)
    }

    @Test
    fun flacVorbisComments() {
        val f = copy("lyrics.flac")
        val audio = AudioFileIO.read(f)
        val tag = (audio.tag as org.jaudiotagger.tag.flac.FlacTag).vorbisCommentTag
        for ((k, v) in all) tag.setField(tag.createField(k, v))
        audio.commit()
        assertAll(read(f))
    }

    @Test
    fun oggVorbisComments() {
        val f = copy("vorbis.ogg")
        val audio = AudioFileIO.read(f)
        val tag = audio.tagOrCreateAndSetDefault as VorbisCommentTag
        for ((k, v) in all) tag.setField(tag.createField(k.lowercase(), v))
        audio.commit()
        assertAll(read(f))
    }

    @Test
    fun mp4FreeformAtoms() {
        val f = copy("plain.m4a")
        val audio = AudioFileIO.read(f)
        val tag = audio.tagOrCreateAndSetDefault as Mp4Tag
        for ((k, v) in all) {
            tag.addField(Mp4TagReverseDnsField(Mp4TagReverseDnsField.IDENTIFIER, "com.apple.iTunes", k.lowercase(), v))
        }
        audio.commit()
        assertAll(read(f))
    }

    private fun opusTags(vararg comments: String): ByteArray {
        val out = ByteArrayOutputStream()
        fun le32(v: Int) = repeat(4) { out.write((v ushr (8 * it)) and 0xFF) }
        out.write("OggS\u0000junk".toByteArray(Charsets.ISO_8859_1))
        out.write("OpusTags".toByteArray())
        val vendor = "libopus".toByteArray()
        le32(vendor.size)
        out.write(vendor)
        le32(comments.size)
        for (c in comments) {
            val b = c.toByteArray()
            le32(b.size)
            out.write(b)
        }
        return out.toByteArray()
    }

    @Test
    fun opusR128Comments() {
        val f = File(tmp.root, "x.opus")
        f.writeBytes(opusTags("TITLE=t", "R128_TRACK_GAIN=-512", "r128_album_gain=256", "bogus"))
        val t = TagPipeline.read(f.path) { TrackTags(title = "MMR", source = TagSource.RETRIEVER) to "audio/ogg" }
        assertEquals("MMR", t.title)
        assertEquals(3.0, t.rgTrackGain!!, 1e-9)
        assertEquals(6.0, t.rgAlbumGain!!, 1e-9)
        assertNull(t.rgTrackPeak)
    }

    @Test
    fun opusScanEdgeCases() {
        assertTrue(ReplayGain.opusComments(ByteArray(0)).isEmpty())
        assertTrue(ReplayGain.opusComments("OpusTags".toByteArray()).isEmpty())
        val full = opusTags("A=1", "B=2")
        // Truncated inside the second comment: the first survives.
        assertEquals(mapOf("A" to "1"), ReplayGain.opusComments(full.copyOf(full.size - 2)))
        // Absurd vendor length.
        val bad = "OpusTags".toByteArray() + byteArrayOf(-1, -1, -1, 0x7f)
        assertTrue(ReplayGain.opusComments(bad).isEmpty())
        // Negative (>= 2^31) comment count.
        val neg = "OpusTags".toByteArray() + ByteArray(4) + byteArrayOf(0, 0, 0, -1)
        assertTrue(ReplayGain.opusComments(neg).isEmpty())
        assertTrue(ReplayGain.readOpus(File("/definitely/not/here.opus")).isEmpty)
        // Vorbis in Ogg: no OpusTags → untouched.
        assertNull(read(copy("vorbis.ogg")).rgTrackGain)
    }

    @Test
    fun withReplayGainCopies() {
        val t = TrackTags().withReplayGain(ReplayGainTags(1.0, 2.0, 0.3, 0.4))
        assertEquals(1.0, t.rgTrackGain!!, 0.0)
        assertEquals(0.4, t.rgAlbumPeak!!, 0.0)
        val wire = t.toWire()
        assertEquals(2.0, wire["rgAlbumGain"])
        assertEquals(0.3, wire["rgTrackPeak"])
    }
}
