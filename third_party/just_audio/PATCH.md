# Vendored just_audio 0.10.6 (FFmpeg audio decoder patch)

Upstream: https://pub.dev/packages/just_audio 0.10.6 (Android code lives in this package itself; there is no
separate `just_audio_android`). License: see `LICENSE` (unchanged). Only `lib/`, `android/`, `darwin/` and the
metadata files were copied (no `example/`, `test/`).

Wired in through `dependency_overrides` in the workspace root `pubspec.yaml`.

## Changes (grep for `OXWALD PATCH`)

1. `AudioPlayer.java` enables Media3 extension renderers after stock MediaCodec renderers and carries the PCM tap.
2. `android/build.gradle.kts` uses Media3 1.5.0 and adds generated audio renderer sources, dynamically linked native
   libraries, and license assets to each build variant.
3. `android/build_ffmpeg.sh` fetches the pinned AndroidX Media3 and FFmpeg sources. The original Media3 JNI and audio
   renderer are compiled as-is. FFmpeg is built with LGPL-compatible flags as three shared libraries.
4. `app/android/app/proguard-rules.pro` keeps classes in `androidx.media3.decoder.ffmpeg`, which Media3 and JNI load by name.

## Decoder and output behavior

The FFmpeg build retains the 11 decoders registered by the previous Jellyfin 1.5.0+1 libraries: FLAC, ALAC, PCM μ-law and A-law, MP3,
AAC, AC-3, E-AC-3, DTS, MLP and TrueHD. Media3 still needs a container extractor. Formats such as APE, WavPack, WMA,
TTA, AIFF, DSD and Musepack remain on the existing media_kit path. Media3's FFmpeg output goes through the same PCM
sink as before. DRM-protected M4P remains outside the playable set.

## Updating

Re-copy `android/` and `lib/` from upstream just_audio and re-apply the patches. Update the Media3 Maven dependency
and pinned Media3 renderer commit together. Verify renderer loading, the enabled codec set and APK contents when
updating the FFmpeg revision. The Android libraries are separate so they can be rebuilt and replaced without linking
the entire application again.

The release asset `ffmpeg-media3-sources.tar.gz` contains both exact source trees and the build script. After extraction,
run `bash build/build_ffmpeg.sh /path/to/ndk/28.2.13676358 /path/to/output` from its root. The script reads the local
sources without Git or network access and puts the replacement libraries in `output/jniLibs`.
