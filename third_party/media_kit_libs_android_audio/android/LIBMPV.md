# Android media-kit audio

This build preserves the Android audio plugin from media_kit_libs_android_audio 1.3.8. The repository builds the JNI helper and libmpv from pinned source in place of importing the prebuilt release JARs. The upstream audio recipe and its patches determine the demuxers and codecs. FFmpeg, Mbed TLS and libxml2 are linked into libmpv, and Android loads libmpv and the JNI helper as separate shared libraries.

The release's `media-kit-libmpv-sources.tar.gz` contains those exact source trees, the recipe and patches, the Waf build tool and a build record with the NDK, CMake and Android ABIs. The source bundle also contains `build_libmpv.sh`, which uses the included sources when `OXWALD_MPV_SOURCE_DIR` is set. Linux build prerequisites are Git, Bash, GNU Make, GCC, pkg-config, Python 3, NASM, Ninja, GNU patch, GNU tar, xz and gzip. Use the Android NDK and CMake versions in `PROVENANCE.txt`.

```sh
tar -xzf media-kit-libmpv-sources.tar.gz
sources="$PWD/media-kit-libmpv-sources"
OXWALD_MPV_SOURCE_DIR="$sources" bash "$sources/build_libmpv.sh" \
  "$ANDROID_HOME/ndk/28.2.13676358" \
  "$ANDROID_HOME/cmake/3.22.1/bin/cmake" "$PWD/libmpv-output" \
  armeabi-v7a arm64-v8a x86_64
```

To test a compatible replacement, edit the extracted library source, repeat the build and replace the two matching files beneath each `lib/<abi>/` in an unpacked APK. Repack with uncompressed native libraries, align with Android Build Tools `zipalign -P 16 -f -v 4`, and sign with your own Android key using `apksigner`. Install on a test device or profile. Android requires the previous installation to use the same signing key for an in-place update. Back up app data before replacing an installation signed by another key. When building the application from its source checkout, set `OXWALD_MPV_SOURCE_DIR` to the edited source directory before running Flutter's Android build command.
