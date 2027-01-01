package com.a41probe.monitor.data

import android.content.Context

/**
 * Flutter + prism_ui 外观与行为偏好（SharedPreferences 持久化，进程内缓存）。
 *
 * 首次启动时兼容迁移原 Compose 版的玻璃档位（`mio_glass`）与首次引导标记（`mio_prefs`），
 * 老用户升级后偏好不丢失。
 */
object AppPreferences {
    private const val PREFS = "mio_flutter_prefs"
    private const val LEGACY_GLASS = "mio_glass"
    private const val LEGACY_MIO = "mio_prefs"

    @Volatile private var cache: MutableMap<String, Any?>? = null

    private fun backgroundGlow(value: Any?): String = when (value) {
        "off" -> "off"
        "rich" -> "rich"
        else -> "soft"
    }

    @Synchronized
    fun init(ctx: Context) {
        load(ctx.applicationContext)
    }

    private fun load(ctx: Context): MutableMap<String, Any?> {
        cache?.let { return it }
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val legacyGlass = ctx.getSharedPreferences(LEGACY_GLASS, Context.MODE_PRIVATE)
            .getInt("glass_level", 0)
        val defaultGlass = when (legacyGlass) {
            1 -> "standard"
            else -> "ultra"
        }
        val legacyOnboard = ctx.getSharedPreferences(LEGACY_MIO, Context.MODE_PRIVATE)
            .getBoolean("onboarding_done", false)

        val m = linkedMapOf<String, Any?>()
        m["themeMode"] = sp.getString("themeMode", "system") ?: "system"
        m["seedColor"] = sp.getInt("seedColor", 0xFF2B6CB0.toInt())
        m["colorStyle"] = sp.getString("colorStyle", "soft") ?: "soft"
        m["backgroundGlow"] = backgroundGlow(sp.all["backgroundGlow"])
        m["backgroundFlow"] = sp.all["backgroundFlow"] as? Boolean ?: false
        m["pureBlack"] = sp.getBoolean("pureBlack", false)
        m["glassQuality"] = sp.getString("glassQuality", defaultGlass).let { if (it == "off" || it == null) "ultra" else it }
        m["floatingBar"] = sp.getBoolean("floatingBar", true)
        m["tabAnimation"] = sp.getString("tabAnimation", "slide") ?: "slide"
        m["reduceMotion"] = sp.getBoolean("reduceMotion", false)
        m["showArtwork"] = sp.getBoolean("showArtwork", true)
        m["artworkSize"] = sp.getString("artworkSize", "medium") ?: "medium"
        m["customTextScale"] = sp.getBoolean("customTextScale", false)
        m["textScale"] = sp.getFloat("textScale", 1.0f).toDouble()
        m["onboardDone"] = sp.getBoolean("onboardDone", legacyOnboard)
        m["sidebarExpanded"] = sp.getBoolean("sidebarExpanded", false)
        m["fontStyle"] = sp.getString("fontStyle", "sans") ?: "sans"
        m["hapticFeedback"] = sp.getBoolean("hapticFeedback", true)
        cache = m
        return m
    }

    @Synchronized
    fun all(ctx: Context): Map<String, Any?> =
        LinkedHashMap(load(ctx.applicationContext))

    @Synchronized
    fun set(ctx: Context, key: String, value: Any?): Map<String, Any?> {
        val app = ctx.applicationContext
        val m = load(app)
        val sp = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val editor = sp.edit()
        if (key == "seedColor" && value is Number) {
            editor.putInt(key, value.toInt())
            editor.apply()
            m[key] = value.toInt()
            return LinkedHashMap(m)
        }
        if (key == "backgroundGlow" && value != null) {
            val glow = backgroundGlow(value)
            editor.putString(key, glow).apply()
            m[key] = glow
            return LinkedHashMap(m)
        }
        if (key == "backgroundFlow" && value != null) {
            val flow = value as? Boolean ?: false
            editor.putBoolean(key, flow).apply()
            m[key] = flow
            return LinkedHashMap(m)
        }
        when (value) {
            null -> editor.remove(key)
            is Boolean -> editor.putBoolean(key, value)
            is Int -> editor.putInt(key, value)
            is Long -> {
                // SharedPreferences 没有 Long 语义的 UI 值时仍支持；seedColor 用 Int
                editor.putLong(key, value)
            }
            is Float -> editor.putFloat(key, value)
            is Double -> editor.putFloat(key, value.toFloat())
            is String -> editor.putString(key, value)
            else -> return LinkedHashMap(m)
        }
        if (value == null) {
            // 恢复默认值而非留 null
            return resetKey(app, key, editor)
        }
        editor.apply()
        m[key] = when (val cur = m[key]) {
            is Double -> (value as? Number)?.toDouble() ?: cur
            is Int -> (value as? Number)?.toInt() ?: value
            else -> value
        }
        return LinkedHashMap(m)
    }

    private fun resetKey(ctx: Context, key: String, editor: android.content.SharedPreferences.Editor): Map<String, Any?> {
        editor.apply()
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val m = LinkedHashMap(load(ctx))
        val def: Any = when (key) {
            "themeMode" -> "system"
            "seedColor" -> 0xFF2B6CB0.toInt()
            "colorStyle" -> "soft"
            "backgroundGlow" -> "soft"
            "backgroundFlow" -> false
            "pureBlack" -> false
            "glassQuality" -> "ultra"
            "floatingBar" -> true
            "tabAnimation" -> "slide"
            "reduceMotion" -> false
            "showArtwork" -> true
            "artworkSize" -> "medium"
            "customTextScale" -> false
            "textScale" -> 1.0
            "onboardDone" -> false
            "sidebarExpanded" -> false
            "fontStyle" -> "sans"
            "hapticFeedback" -> true
            else -> false
        }
        when (def) {
            is Int -> editor.putInt(key, def).apply()
            is Double -> editor.putFloat(key, def.toFloat()).apply()
            is Boolean -> editor.putBoolean(key, def).apply()
            else -> editor.putString(key, def.toString()).apply()
        }
        m[key] = def
        // sp 已落盘，确保读回一致
        cache = m
        return LinkedHashMap(m).also { sp.all }
    }
}
