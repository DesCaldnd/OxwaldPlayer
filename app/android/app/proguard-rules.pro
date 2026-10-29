
# FFmpeg extension is instantiated reflectively by DefaultRenderersFactory; JNI calls back into these.
-keep class androidx.media3.decoder.ffmpeg.** { *; }
