# JAudioTagger (net.jthink:jaudiotagger) — consumed by the app's R8 run.
# Frame bodies and tag field classes are created reflectively (Class.forName("...FrameBody" + id),
# getDeclaredConstructor().newInstance()), so names and constructors must survive shrinking/obfuscation.
-keep class org.jaudiotagger.** { *; }
-keepclassmembers enum org.jaudiotagger.** { *; }

# Desktop-only code paths (StandardArtwork/StandardImageHandler use AWT/ImageIO/Swing; tests use java.awt).
# On Android TagOptionSingleton.setAndroid(true) selects AndroidArtwork, so these are never reached.
-dontwarn java.awt.**
-dontwarn javax.imageio.**
-dontwarn javax.swing.**
-dontwarn javax.sound.**
-dontwarn java.beans.**
