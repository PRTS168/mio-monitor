package com.a41probe.monitor

import android.content.Intent
import android.graphics.Color as AndroidColor
import android.os.Build
import android.os.Bundle
import com.a41probe.monitor.data.MioBridge
import com.a41probe.monitor.haptics.MioHapticChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Flutter 宿主 Activity（内嵌官方 Flutter 3.50.4 引擎运行 prism_ui 原版库）。
 *
 * 原生职责精简为：生命周期转发（采样保温 / 唤醒）、edge-to-edge 与系统导航栏透明处理、
 * 崩溃日志安装，以及挂载 MioBridge（MethodChannel + EventChannel）。
 * 所有画面、卡片、列表、导航、弹窗、Sheet、菜单与动效均由 Flutter + prism_ui 原生渲染。
 */
class MainActivity : FlutterActivity() {
    private var bridge: MioBridge? = null
    private var haptics: MioHapticChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        CrashCatcher.install(this)
        super.onCreate(savedInstanceState)
        @Suppress("DEPRECATION")
        window.statusBarColor = AndroidColor.TRANSPARENT
        @Suppress("DEPRECATION")
        window.navigationBarColor = AndroidColor.TRANSPARENT
        // v0.28.7: 关闭系统“导航栏对比度强制”，消除底部 Dock 下方半透明 scrim 硬边亮带
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val b = MioBridge(this)
        bridge = b
        b.attach(flutterEngine.dartExecutor.binaryMessenger)
        haptics = MioHapticChannel(this).also {
            it.attach(flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    override fun onResume() {
        super.onResume()
        haptics?.onForeground()
        bridge?.onForeground()
    }

    override fun onPause() {
        haptics?.onBackground()
        bridge?.onBackground()
        super.onPause()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        bridge?.onNewIntentForBridge()
    }

    @Deprecated("Legacy activity result required by the FlutterActivity host")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        bridge?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        haptics?.dispose()
        haptics = null
        bridge?.dispose()
        bridge = null
        super.onDestroy()
    }
}
