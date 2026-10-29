# Vendored just_audio 0.10.6 (FFmpeg audio decoder patch)

Upstream: https://pub.dev/packages/just_audio 0.10.6 (Android code lives in this package itself; there is no
separate `just_audio_android`). License: see `LICENSE` (unchanged). Only `lib/`, `android/`, `darwin/` and the
metadata files were copied (no `example/`, `test/`).

Wired in through `dependency_overrides` in the workspace root `pubspec.yaml`.

## Changes (grep for `OXWALD PATCH`)

1. `android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java`: the inner `DefaultRenderersFactory` gets
   `.setExtensionRendererMode(EXTENSION_RENDERER_MODE_ON)`. ON appends `FfmpegAudioRenderer` after the MediaCodec
   renderers, so FFmpeg is used only when no platform decoder accepts the format (PREFER would force FFmpeg for
   MP3/AAC/FLAC too). The renderer is loaded reflectively; if the class is missing nothing changes.
2. `android/build.gradle.kts`: ExoPlayer/Media3 1.4.1 -> 1.5.0 (the prebuilt decoder is built against 1.5.0) and
   `implementation("org.jellyfin.media3:media3-ffmpeg-decoder:1.5.0+1")` (Maven Central, ships
   `libffmpegJNI.so` for arm64-v8a, armeabi-v7a, x86, x86_64; 16 KB page aligned).
3. `app/android/app/proguard-rules.pro` (app, not this package): keep `androidx.media3.decoder.ffmpeg.**`.

## Updating

Re-copy the new upstream `android/` + `lib/`, re-apply the two edits above, and pick the jellyfin artifact whose
version is `<media3 version>+N` (see maven-metadata.xml under org/jellyfin/media3/media3-ffmpeg-decoder). Drop the
override once upstream just_audio exposes extension renderers.

## What the FFmpeg decoder covers (verified from the 1.5.0+1 / 1.9.0+1 binaries)

Decoders in libffmpegJNI.so: alac, ac3/eac3, truehd/mlp, dca (DTS), wavpack, wmav1/wmav2/wmapro/wmalossless, atrac3,
dsd_lsbf/msbf(+planar), vorbis, opus, flac, mp3, aac, amrnb/amrwb, pcm_alaw/mulaw, musepack7/8.
BUT `FfmpegLibrary` only accepts these MIME types: mp4a-latm, mpeg (L1/L2/L3), ac3, eac3, eac3-joc, true-hd, dts,
dts-hd, vorbis, opus, amr-nb/wb, flac, alac, alaw, mulaw. So WavPack, WMA, DSD, MPC are compiled in but unreachable
through ExoPlayer, and there is no APE/TTA decoder at all.

More importantly the extension is a *decoder* only: ExoPlayer still needs a container *extractor* (MP4, Matroska,
Ogg, WAV, FLAC, MP3, ADTS, AC-3, TS, ...). Media3 has none for APE, WavPack (.wv), ASF/WMA, TTA, AIFF, DSF/DFF
or MPC, so those files remain unplayable until a demuxer is added (e.g. a custom FFmpeg-based extractor/DataSource).

Net effect today: ALAC in .m4a, AC-3/E-AC-3/DTS/TrueHD in MP4/MKA/MKV/TS and raw .ac3/.eac3, and anything in those
containers whose codec the device has no hardware decoder for. M4P stays unplayable (DRM).
