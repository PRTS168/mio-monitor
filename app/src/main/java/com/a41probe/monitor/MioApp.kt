package com.a41probe.monitor

import android.app.Application
import com.a41probe.monitor.data.AppPreferences

/**
 * 自定义 Application：进程最早期安装 CrashCatcher 并加载外观/行为偏好。
 * 旧 Compose 主题单例（GlassConfig/MioHaptics/ThemeConfig/SpecialConfig）已随 Compose UI 一并退役。
 */
class MioApp : Application() {
    override fun onCreate() {
        super.onCreate()
        CrashCatcher.install(this)
        AppPreferences.init(this)
    }
}
