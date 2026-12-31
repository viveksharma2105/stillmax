# Flutter & Stillmax native bridge
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

-keep class com.stillmax.MainActivity { *; }
-keep class com.stillmax.StillmaxNotificationListenerService { *; }
-keep class com.stillmax.StillmaxDeviceAdminReceiver { *; }

# Isar native library bindings
-keep class dev.isar.** { *; }
-dontwarn dev.isar.**

# Silence optional Play Core deferred-component warnings in Flutter release R8
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
