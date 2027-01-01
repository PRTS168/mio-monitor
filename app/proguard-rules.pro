# A41 Probe — R8 规则
# Flutter / Shizuku 库自带 consumer rules；此处仅保留项目级兜底。

# Shizuku 通过 Binder 跨进程调用，保留公开 API 入口以防反射删名
-keep class rikka.shizuku.** { *; }
-keep class moe.shizuku.** { *; }

# 数据模型字段被序列化/反射使用处保留（CSV 导出走显式代码，无需 keep，兜底注释）

# Embedded Flutter engine & Dart plugin entrypoints
-keep class io.flutter.** { *; }
-keep class com.a41probe.monitor.** { *; }

# Flutter embeds optional Google Play deferred-component entrypoints. This app
# packages its Dart code/assets in the APK and uses MioApp, not SplitCompat.
# Keep R8 enabled while allowing only these absent, unused Play Core types.
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task
