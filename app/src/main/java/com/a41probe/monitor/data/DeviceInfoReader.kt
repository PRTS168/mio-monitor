package com.a41probe.monitor.data

import android.content.Context
import android.os.Build
import android.os.Environment
import android.os.StatFs
import java.io.File
import java.util.Locale

/** 设备静态信息运行时真读（迁移自原 SettingsScreen 私有函数，去 UI 依赖）。 */
object DeviceInfoReader {

    fun readSoc(): String {
        if (Build.VERSION.SDK_INT >= 31) {
            val m = Build.SOC_MODEL
            val man = Build.SOC_MANUFACTURER
            if (!m.isNullOrBlank()) return if (!man.isNullOrBlank()) "$man $m" else m
        }
        return try {
            File("/proc/cpuinfo").readLines()
                .firstOrNull { it.startsWith("Hardware") || it.startsWith("Processor") }
                ?.substringAfter(":")?.trim()?.takeIf { it.isNotBlank() }
                ?: "未知 SoC（Build 未提供）"
        } catch (e: Exception) { "未知 SoC（Build 未提供）" }
    }

    fun readKernel(): String {
        return try {
            File("/proc/version").readText().trim()
                .substringAfter("Linux version ", "")
                .takeIf { it.isNotBlank() }?.substringBefore(" ")?.let { "Linux $it" } ?: "–"
        } catch (e: Exception) { "–" }
    }

    fun readMem(): String {
        return try {
            val kb = File("/proc/meminfo").readLines()
                .firstOrNull { it.startsWith("MemTotal") }
                ?.substringAfter(":")?.trim()?.substringBefore(" ")?.toLongOrNull() ?: return "–"
            String.format(Locale.US, "%.1f GB", kb / 1048576f)
        } catch (e: Exception) { "–" }
    }

    fun readStorage(): String {
        return try {
            val st = StatFs(Environment.getDataDirectory().path)
            String.format(Locale.US, "%.1f GB", st.totalBytes / 1e9)
        } catch (e: Exception) { "–" }
    }

    fun readScreen(ctx: Context): String {
        val dm = ctx.resources.displayMetrics
        val density = dm.density
        return String.format(
            Locale.US, "%d × %d px · %.1f:1 (%.1f dp宽)",
            dm.widthPixels, dm.heightPixels, density, dm.widthPixels / density,
        )
    }

    fun readRefreshRate(ctx: Context): String = try {
        val activity = ctx as? android.app.Activity
        val hz = if (Build.VERSION.SDK_INT >= 30 && activity != null) {
            activity.display?.refreshRate ?: 0f
        } else {
            @Suppress("DEPRECATION")
            ctx.resources.displayMetrics.let { 60f }
        }
        if (hz > 0f) String.format(Locale.US, "%.0f Hz", hz) else "60 Hz"
    } catch (_: Exception) { "–" }

    fun map(ctx: Context): Map<String, Any?> {
        val appVer = runCatching {
            val pi = ctx.packageManager.getPackageInfo(ctx.packageName, 0)
            pi.versionName ?: ""
        }.getOrDefault("")
        val plat = runCatching { PlatformDetector.get() }.getOrNull()
        return linkedMapOf(
            "manufacturer" to (Build.MANUFACTURER ?: ""),
            "brand" to (Build.BRAND ?: ""),
            "model" to (Build.MODEL ?: ""),
            "device" to (Build.DEVICE ?: ""),
            "product" to (Build.PRODUCT ?: ""),
            "android" to (Build.VERSION.RELEASE ?: ""),
            "sdk" to Build.VERSION.SDK_INT,
            "securityPatch" to (if (Build.VERSION.SDK_INT >= 23) Build.VERSION.SECURITY_PATCH else ""),
            "abi" to (Build.SUPPORTED_ABIS?.firstOrNull() ?: ""),
            "soc" to readSoc(),
            "socName" to (plat?.socName ?: ""),
            "platform" to (plat?.platform?.tag ?: ""),
            "kernel" to readKernel(),
            "mem" to readMem(),
            "storage" to readStorage(),
            "screen" to readScreen(ctx),
            "refreshRate" to readRefreshRate(ctx),
            "appVersion" to appVer,
        )
    }
}
