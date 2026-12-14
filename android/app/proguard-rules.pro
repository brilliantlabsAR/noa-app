# Flutter Wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# Flutter Foreground Task - Critical for Release builds
-keep class com.pravera.flutter_foreground_task.** { *; }
-keep class com.pravera.flutter_foreground_task.service.** { *; }
-keep class com.pravera.flutter_foreground_task.models.** { *; }
-keep class com.pravera.flutter_foreground_task.utils.** { *; }

# Audio Session - Required for audio routing
-keep class com.ryanheise.audio_session.** { *; }

# Frame BLE - Bluetooth functionality
-keep class com.brilliant.frame_ble.** { *; }

# LiveKit - Audio/Video streaming
-keep class io.livekit.** { *; }
-keep class org.webrtc.** { *; }

# Bluetooth and system services
-keep class android.bluetooth.** { *; }
-keep class android.companion.** { *; }
-keep class android.media.** { *; }
-keep class android.app.NotificationManager { *; }
-keep class android.app.NotificationChannel { *; }

# Keep native methods and callbacks
-keepclasseswithmembernames class * {
    native <methods>;
}

# Keep callback methods for Flutter plugins
-keepclassmembers class * {
    @io.flutter.plugin.common.MethodChannel$Result *;
}

# Keep Flutter engine methods
-keep class io.flutter.embedding.engine.FlutterEngine { *; }
-keep class io.flutter.embedding.android.FlutterActivity { *; }
-keep class io.flutter.embedding.android.FlutterFragmentActivity { *; }

# Notification handling for foreground service
-keep class * extends android.app.Service
-keep class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}

# Retrofit/OkHttp (if used for API calls)
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn retrofit2.**
-keep class retrofit2.** { *; }

# Gson (if used for JSON serialization)
-keepattributes Signature
-keepattributes *Annotation*
-keep class sun.misc.Unsafe { *; }
-keep class com.google.gson.stream.** { *; }
# All of Gson, as maplibre 0.3's consumer rules kept it before 0.4: TheStageCore
# and flutter_local_notifications use it, and Gson reflects on its own types.
-keep class com.google.gson.** { *; }

# Keep custom classes
-keep class xyz.brilliant.noa.** { *; }

# TheStage qlip_sdk Flutter plugin (on-device AI). TheStageCore.aar carries its
# own R8 rules for the SDK (ai.thestage.qlip, LiteRT-LM, AI packs, WorkManager).
-keep class ai.thestage.qlip_sdk.** { *; }

# Prevent obfuscation of method channel names and callback methods
-keepattributes *Annotation*,InnerClasses,Signature,EnclosingMethod

# Keep enum fields and methods
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task