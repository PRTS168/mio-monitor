package com.a41probe.monitor.data

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import com.a41probe.monitor.BuildConfig
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 原 SettingsScreen 的 CSV 导出逻辑，逐字段等价迁移为无 UI 依赖的数据工具。
 *
 * - 保留 UTF-8 BOM、全字段引号转义、META / RAW / RENDERED 三段结构；
 * - 保留 MediaStore 写入「下载/Mio」目录、清理过期导出（仅保留最近 5 个，且严格限定 RELATIVE_PATH）；
 * - 写盘在协程 Dispatchers.IO 执行，结果字符串通过 Flutter BannerHost 原生提示条呈现。
 */
object CsvExporter {
    private val exporting = AtomicBoolean(false)
    data class Document(val name: String, val content: String)

    /** RFC4180 引号转义：双引号包裹，内部 `"` → `""`。 */
    fun csvEscape(s: String): String = "\"" + s.replace("\"", "\"\"") + "\""

    suspend fun export(ctx: Context, s: Snapshot): String {
        if (!exporting.compareAndSet(false, true)) return "正在导出中，请稍候"
        try {
            val document = prepare(ctx, s)
            return writeToDownloads(ctx.applicationContext, document.name, document.content)
        } finally {
            exporting.set(false)
        }
    }

    fun prepare(ctx: Context, s: Snapshot): Document {
        val samples = sampleOnceSensors(ctx.applicationContext)
        val content = buildCsv(ctx.applicationContext, s, samples)
        val name = "Mio-" + SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).format(Date()) + ".csv"
        return Document(name, content)
    }

    /** 一次性短暂采样 5 类传感器（16~350ms 内回调），随后立即注销不耗电。 */
    fun sampleOnceSensors(ctx: Context, waitMs: Long = 350L): Map<Int, FloatArray> {
        val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return emptyMap()
        val sensors = ConcurrentHashMap<Int, FloatArray>()
        val wantedTypes = listOf(1, 2, 4, 5, 8) // accel / mag / gyro / light / proximity
        val sensorListeners = ArrayList<SensorEventListener>()
        for (stype in wantedTypes) {
            val sensor = sm.getDefaultSensor(stype) ?: continue
            val l = object : SensorEventListener {
                override fun onSensorChanged(e: SensorEvent) { sensors[stype] = e.values.copyOf() }
                override fun onAccuracyChanged(s: Sensor?, a: Int) {}
            }
            runCatching { sm.registerListener(l, sensor, SensorManager.SENSOR_DELAY_UI) }
            sensorListeners.add(l)
        }
        try {
            Thread.sleep(waitMs)
        } finally {
            sensorListeners.forEach { runCatching { sm.unregisterListener(it) } }
        }
        return sensors.toMap()
    }

    fun writeToDownloads(ctx: Context, name: String, content: String): String {
        return runCatching {
            if (Build.VERSION.SDK_INT >= 29) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, name)
                    put(MediaStore.Downloads.MIME_TYPE, "text/csv")
                    put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Mio")
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val uri = ctx.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: error("插入下载目录失败")
                try {
                    ctx.contentResolver.openOutputStream(uri)?.use { it.write(content.toByteArray(Charsets.UTF_8)) }
                        ?: error("写入失败")
                    ctx.contentResolver.update(uri, ContentValues().apply {
                        put(MediaStore.Downloads.IS_PENDING, 0)
                    }, null, null)
                } catch (t: Throwable) {
                    runCatching { ctx.contentResolver.delete(uri, null, null) }
                    throw t
                }
                ctx.contentResolver.query(
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    arrayOf(MediaStore.Downloads._ID),
                    "${MediaStore.Downloads.DISPLAY_NAME} LIKE ? AND ${MediaStore.Downloads.RELATIVE_PATH} = ?",
                    arrayOf("Mio-%.csv", Environment.DIRECTORY_DOWNLOADS + "/Mio/"), null,
                )?.use { c ->
                    val ids = mutableListOf<Long>()
                    while (c.moveToNext()) ids.add(c.getLong(0))
                    ids.sortedDescending().drop(5).forEach { id ->
                        runCatching {
                            ctx.contentResolver.delete(
                                ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id),
                                null, null,
                            )
                        }
                    }
                }
                "已导出至 下载/Mio/$name"
            } else {
                error("请使用系统文件选择器保存")
            }
        }.getOrElse { "导出失败: ${it.message}" }
    }

    /**
     * 构建完整 CSV 文本（纯函数，不访问 UI，便于 JVM 单测）。
     */
    fun buildCsv(ctx: Context, s: Snapshot, sensors: Map<Int, FloatArray>): String {
        val manufacturer = Build.MANUFACTURER ?: ""
        val model = Build.MODEL ?: ""
        val name = if (model.startsWith(manufacturer, ignoreCase = true)) model else "$manufacturer $model"
        return buildCsv(s, sensors, name, "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
    }

    internal fun buildCsv(
        s: Snapshot, sensors: Map<Int, FloatArray>, deviceName: String, version: String,
        now: Long = System.currentTimeMillis(),
    ): String {
        val sb = StringBuilder()
        val b = s.battery
        val f1 = Locale.US
        sb.append('\uFEFF')
        fun csv(s: String): String = csvEscape(s)
        sb.append("# META\n")
        sb.append("key,value,unit\n")
        fun row(k: String, v: String, u: String = "") = sb.append("${csv(k)},${csv(v)},${csv(u)}\n")
        row("meta.exported_at", SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US).format(Date(now)))
        row("meta.exported_epoch_ms", now.toString())
        row("meta.device", deviceName)
        row("meta.app_version", version)

        sb.append("# RAW - readings as read (raw unit / no conversion / no filter)\n")
        sb.append("key,value,raw_unit,source\n")
        fun raw(k: String, v: String, u: String, srcPath: String) = sb.append("${csv(k)},${csv(v)},${csv(u)},${csv(srcPath)}\n")
        raw("battery.capacity", b.capacity?.toString() ?: "", "%", "/sys/class/power_supply/battery/capacity")
        raw("battery.voltage_now", b.voltageNowUv?.toString() ?: "", "uV", "/sys/class/power_supply/battery/voltage_now")
        raw("battery.current_now", b.currentNowUa?.toString() ?: "", "uA", "/sys/class/power_supply/battery/current_now")
        raw("battery.power_now", b.powerNowUw?.toString() ?: "", "uW", "/sys/class/power_supply/battery/power_now")
        raw("battery.temp", b.tempRaw?.toString() ?: "", "0.1C", "/sys/class/power_supply/battery/temp")
        raw("battery.temp_bm", b.tempBmRaw?.toString() ?: "", "0.1C", "ACTION_BATTERY_CHANGED EXTRA_TEMPERATURE")
        raw("battery.charge_full", b.chargeFullUah?.toString() ?: "", "uAh", "/sys/class/power_supply/battery/charge_full")
        raw("battery.charge_full_design", b.chargeDesignUah?.toString() ?: "", "uAh", "/sys/class/power_supply/battery/charge_full_design")
        raw("battery.cycle_count", b.cycleCount?.toString() ?: "", "count", "/sys/class/power_supply/battery/cycle_count")
        raw("battery.status", b.status ?: "", "", "/sys/class/power_supply/battery/status")
        raw("battery.health", b.health ?: "", "", "/sys/class/power_supply/battery/health")
        raw("battery.technology", b.tech ?: "", "", "/sys/class/power_supply/battery/technology")
        raw("battery.charge_type", b.chargeType ?: "", "", "/sys/class/power_supply/battery/charge_type")
        fun voltUnit(raw: Long?): String = if (raw != null && raw > 100_000) "uV" else "mV"
        fun currUnit(raw: Long?): String = if (raw != null && raw > 10_000) "uA" else "mA"
        fun cpuUnit(raw: Int?): String = if (raw != null && raw > 100_000) "kHz" else "MHz"
        raw("charger.input_voltage_now", b.inputVoltUv?.toString() ?: "", voltUnit(b.inputVoltUv), "power_supply usb/ucsi/adapter")
        raw("charger.input_current_now", b.inputCurUa?.toString() ?: "", currUnit(b.inputCurUa), "power_supply usb/ucsi/adapter")
        s.cores.forEach { c ->
            raw("cpu${c.index}.scaling_cur_freq", c.freqKHz?.toString() ?: "", cpuUnit(c.freqKHz), "/sys/devices/system/cpu/cpu${c.index}/cpufreq/scaling_cur_freq")
            raw("cpu${c.index}.scaling_max_freq", c.maxKHz?.toString() ?: "", cpuUnit(c.maxKHz), "/sys/devices/system/cpu/cpu${c.index}/cpufreq/scaling_max_freq")
        }
        s.governor?.let { raw("cpu.scaling_governor", it, "", "/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor") }
        raw("gpu.gpu_busy_percentage", s.gpu.busyPercent?.toString() ?: "", "%", "/sys/class/kgsl/kgsl-3d0/gpu_busy_percentage")
        s.gpu.freqRaw?.let { rv ->
            raw("gpu.freq_raw", rv.toString(), "Hz/kHz(见node)", s.gpu.freqNode ?: "")
        }
        s.thermalAll.forEach { z ->
            raw("thermal.${z.name}", z.tempMC?.toString() ?: "", "mC", "/sys/class/thermal/thermal_zone${z.id}/temp")
        }
        s.procStat?.let { raw("proc_stat.cpu_total", it, "jiffies", "/proc/stat") }
        s.coreStat.forEachIndexed { i, line ->
            raw("proc_stat.cpu$i", line, "jiffies", "/proc/stat")
        }
        raw("loadavg", s.loadStr ?: "", "", "/proc/loadavg")
        s.mem?.let { m ->
            raw("mem.MemTotal", m.totalKB.toString(), "kB", "/proc/meminfo")
            raw("mem.MemFree", m.freeKB.toString(), "kB", "/proc/meminfo")
            raw("mem.MemAvailable", m.availKB.toString(), "kB", "/proc/meminfo")
            raw("mem.Cached", m.cachedKB.toString(), "kB", "/proc/meminfo")
            raw("mem.SwapTotal", m.swapTotalKB.toString(), "kB", "/proc/meminfo")
            raw("mem.SwapFree", m.swapFreeKB.toString(), "kB", "/proc/meminfo")
        }

        sb.append("# RENDERED - values shown on screen (same conversion/filter as UI)\n")
        sb.append("key,value,unit,page\n")
        fun ren(k: String, v: String, u: String, pg: String) = sb.append("${csv(k)},${csv(v)},${csv(u)},${csv(pg)}\n")
        ren("battery.capacity", b.capacity?.toString() ?: "", "%", "仪表盘/电池")
        ren("battery.power_battery", b.powerShown?.let { "%.1f".format(f1, it) } ?: "", "W", "仪表盘/电池")
        ren("battery.power_shown", b.uiPowerW?.let { "%.1f".format(f1, it) } ?: "", "W", "电池")
        ren("battery.charge_mode", b.chargeMode, "", "电池")
        ren("battery.voltage", b.voltage?.let { "%.1f".format(f1, it) } ?: "", "V", "电池")
        ren("battery.current", b.currentDisplay?.let { "%.1f".format(f1, it) } ?: "", "A", "电池")
        ren("battery.temp", b.tempC?.let { "%.1f".format(f1, it) } ?: "", "C", "电池")
        ren("battery.temp_bm", b.tempBmC?.let { "%.1f".format(f1, it) } ?: "", "C", "电池")
        ren("battery.health_percent", b.healthPercent?.let { "%.0f".format(f1, it) } ?: "", "%", "电池")
        ren("battery.charge_full", b.chargeFull?.toString() ?: "", "mAh", "电池")
        ren("battery.charge_design", b.chargeDesign?.toString() ?: "", "mAh", "电池")
        ren("battery.cycle", b.cycleCount?.toString() ?: "", "次", "电池")
        ren("charger.input_voltage", b.inputVoltV?.let { "%.1f".format(f1, it) } ?: "", "V", "电池")
        ren("charger.input_current", b.inputCurA?.let { "%.1f".format(f1, it) } ?: "", "A", "电池")
        ren("charger.input_power", b.inputPowerW?.let { "%.1f".format(f1, it) } ?: "", "W", "电池")
        ren("cpu.total_percent", s.cpuTotalPercent?.let { "%.0f".format(f1, it) } ?: "", "%", "仪表盘/CPU")
        s.cores.forEach { c ->
            ren("cpu${c.index}.freq", c.freqMHz?.toString() ?: "", "MHz", "CPU")
            ren("cpu${c.index}.max", c.maxMHz?.toString() ?: "", "MHz", "CPU")
        }
        s.corePercent.forEachIndexed { i, pct ->
            ren("cpu$i.usage", pct?.toString() ?: "", "%", "CPU")
        }
        s.governor?.let { ren("cpu.governor", it, "", "CPU") }
        ren("gpu.busy", s.gpu.busyPercent?.toString() ?: "", "%", "GPU")
        ren("gpu.freq", s.gpu.freqMHz?.toString() ?: "", "MHz", "GPU")
        ren("gpu.temp0", s.gpu.temp0C?.let { "%.1f".format(f1, it) } ?: "", "C", "GPU")
        ren("gpu.temp1", s.gpu.temp1C?.let { "%.1f".format(f1, it) } ?: "", "C", "GPU")
        s.maxThermal?.let { z -> ren("thermal.junction_max", z.tempC?.let { x -> "%.1f".format(f1, x) } ?: "", "C", "温度") }
        ren("thermal.avg", s.thermalAvg?.let { "%.1f".format(f1, it) } ?: "", "C", "温度")
        s.thermalAll.filter { it.name.startsWith("skin") && it.tempC != null && it.tempC > 0 }
            .maxByOrNull { it.tempC!! }?.let { z ->
                ren("thermal.shell_max", z.tempC?.let { x -> "%.1f".format(f1, x) } ?: "", "C", "温度")
                ren("thermal.shell_name", z.name, "", "温度")
            }
        ThermalReader.topN(s.thermalAll.filter { it.name != "tof-therm" }, 8).forEach { z ->
            ren("thermal_top.${z.name}", z.tempC?.let { "%.1f".format(f1, it) } ?: "", "C", "温度")
        }
        s.mem?.let { m ->
            ren("mem.used_percent", m.usedPercent.toString(), "%", "内存")
            ren("mem.total", "%.1f".format(f1, m.totalGB), "GB", "内存")
            ren("mem.available", "%.1f".format(f1, m.availGB), "GB", "内存")
            ren("mem.swap_used", "%.1f".format(f1, m.swapUsedGB), "GB", "内存")
        }
        ren("loadavg", s.loadStr ?: "", "", "仪表盘")
        sensors[1]?.let { v ->
            ren("sensor.accel_x", "%.2f".format(f1, v[0]), "m/s²", "传感器")
            ren("sensor.accel_y", "%.2f".format(f1, v[1]), "m/s²", "传感器")
            ren("sensor.accel_z", "%.2f".format(f1, v[2]), "m/s²", "传感器")
        }
        sensors[2]?.let { v ->
            ren("sensor.mag_x", "%.2f".format(f1, v[0]), "uT", "传感器")
            ren("sensor.mag_y", "%.2f".format(f1, v[1]), "uT", "传感器")
            ren("sensor.mag_z", "%.2f".format(f1, v[2]), "uT", "传感器")
        }
        sensors[4]?.let { v ->
            ren("sensor.gyro_x", "%.3f".format(f1, v[0]), "rad/s", "传感器")
            ren("sensor.gyro_y", "%.3f".format(f1, v[1]), "rad/s", "传感器")
            ren("sensor.gyro_z", "%.3f".format(f1, v[2]), "rad/s", "传感器")
        }
        sensors[5]?.let { v ->
            ren("sensor.light", "%.1f".format(f1, v[0]), "lux", "传感器")
        }
        sensors[8]?.let { v ->
            ren("sensor.proximity", "%.1f".format(f1, v[0]), "cm", "传感器")
        }
        return sb.toString()
    }
}
