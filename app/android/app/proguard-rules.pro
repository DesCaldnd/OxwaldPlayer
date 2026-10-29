
# FFmpeg extension is instantiated reflectively by DefaultRenderersFactory; JNI calls back into these.
-keep class androidx.media3.decoder.ffmpeg.** { *; }

# ONNX Runtime: libonnxruntime4j_jni.so looks up these classes, fields and methods by name via JNI
# (OrtException, TensorInfo, OnnxMap, ...). The AAR ships no consumer rules, so without this R8 renames/strips
# them and the app aborts on the first model load («Запустить анализ сейчас»).
-keep class ai.onnxruntime.** { *; }
-keepclassmembers class ai.onnxruntime.** { *; }

# media_kit Android helper is called from libmediakitandroidhelper.so via JNI.
-keep class com.alexmercerind.mediakitandroidhelper.** { *; }
