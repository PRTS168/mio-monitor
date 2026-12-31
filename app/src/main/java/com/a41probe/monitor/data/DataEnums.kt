package com.a41probe.monitor.data

/**
 * 采集权限档（纯数据枚举，不依赖任何 UI 框架）。
 *
 * 原版定义位于旧 Compose `ui/theme/Ink.kt`（附带了 Compose `Color` 属性）。
 * 在迁移到内嵌 Flutter + prism_ui 后，将纯枚举提取到 data 包，保持 tag 值与语义完全不变，
 * 使 [Readers]、[SnapshotCollector]、[Models] 无需任何 UI 依赖即可运行。
 */
enum class Priv(val tag: String) {
    FREE("—"),
    SHIZUKU("S"),
    ROOT("R");

    companion object { fun of(tag: String) = entries.firstOrNull { it.tag == tag } ?: FREE }
}

/** 数据状态机（与原版完全一致）。 */
enum class DataState { OK, NEED_PRIV, UNAVAILABLE, STALE }
