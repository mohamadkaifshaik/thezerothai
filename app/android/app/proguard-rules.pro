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

# FFmpegKit invokes Java callbacks directly from native libffmpegkit.so via JNI.
-keep class com.arthenica.ffmpegkit.** { *; }

# Keep native JNI methods across all plugins (FRB/MLS, SQLite, Crashlytics, etc.).
-keepclasseswithmembernames class * {
    native <methods>;
}

# Flutter's PlayStoreDeferredComponentManager references optional Play Core
# classes that are not bundled when deferred components are unused.
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
