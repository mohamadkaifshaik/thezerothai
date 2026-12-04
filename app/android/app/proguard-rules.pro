# Keep attributes required by Crashlytics stack traces, Kotlin metadata, and
# serialization/reflection used by Firebase, RevenueCat, and AndroidX libraries.
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,SourceFile,LineNumberTable

# Flutter engine & plugin entry points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep native JNI methods across all plugins (FRB/MLS, SQLite, Crashlytics, etc.).
-keepclasseswithmembernames class * {
    native <methods>;
}

# Flutter's PlayStoreDeferredComponentManager references optional Play Core
# classes that are not bundled when deferred components are unused.
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# Media3 keeps an android.media.metrics.LogSessionId (API 31+) in fields that
# stay null below API 31. Without this rule R8 merges those classes, widens the
# fields to Object and casts back to LogSessionId where they are read; the cast
# must resolve the class even for null, so on Android 11 and older every video
# transcode (Transformer.start) crashed with NoClassDefFoundError. Kept fields
# keep their type and their classes unmerged, so no such cast is emitted.
-keepclassmembers class androidx.media3.** {
    android.media.metrics.LogSessionId *;
}
