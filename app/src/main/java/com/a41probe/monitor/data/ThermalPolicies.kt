package com.a41probe.monitor.data

/** Unit conversions follow the source ABI; the magnitude of a value never chooses its unit. */
internal object ThermalSemantics {
    private val electricalZone = Regex(
        "^(?:pm\\d+[a-z0-9]*[-_])?(?:bcl[-_](?:lvl|level|voltage|current|percentage|percent)\\d*|ibat[-_]lvl\\d*|vbat|isense[-_]trim)$",
        RegexOption.IGNORE_CASE,
    )
    private val chipZone = Regex(
        "^(?:cpu(?:ss)?|gpu(?:ss)?)(?:$|[-_0-9])|^(?:mtktscpu|mt-cpu|mttcpu|big-thermal|little-thermal|g3d)(?:$|[-_0-9])",
        RegexOption.IGNORE_CASE,
    )
    private val typeNames = listOf(
        "CPU", "GPU", "BATTERY", "SKIN", "USB_PORT", "POWER_AMPLIFIER",
        "BCL_VOLTAGE", "BCL_CURRENT", "BCL_PERCENTAGE", "NPU", "TPU", "DISPLAY",
        "MODEM", "SOC", "WIFI", "CAMERA", "FLASHLIGHT", "SPEAKER", "AMBIENT", "POGO",
    )

    fun isElectricalZone(name: String): Boolean = electricalZone.matches(name.trim())
    /** Ambiguous vendor names need live HAL type evidence, never a device-name blacklist. */
    fun temperatureZones(zones: List<ThermalZone>, hal: ThermalHalReader.HalData?): List<ThermalZone> =
        zones.filterNot { zone ->
            isElectricalZone(zone.name) || zone.name.trim().lowercase() in (hal?.nonTemperatureNames ?: emptySet())
        }
    fun isChipZone(name: String): Boolean = chipZone.containsMatchIn(name.trim())
    fun isTemperatureType(type: Int): Boolean = type !in 6..8
    fun milliCelsius(raw: Int?): Double? = Units.safeTemp(raw?.div(1000.0))
    fun deciCelsius(raw: Int?): Double? = Units.safeTemp(raw?.div(10.0))
    fun batteryTemperature(sysfsRaw: Int?, broadcastRaw: Int?): Double? =
        deciCelsius(sysfsRaw) ?: deciCelsius(broadcastRaw)
    fun typeId(raw: String): Int? = raw.trim().let { value ->
        value.toIntOrNull() ?: typeNames.indexOfFirst { it.equals(value, ignoreCase = true) }.takeIf { it >= 0 }
            ?: (-1).takeIf { value.equals("UNKNOWN", ignoreCase = true) }
    }
    fun typeName(type: Int): String = typeNames.getOrNull(type) ?: if (type == -1) "UNKNOWN" else type.toString()
}

/** Accept Android framework and older HIDL dumps without treating the cached section as live. */
internal object ThermalDumpParser {
    private val temperature = Regex("\\bTemperature\\s*\\{([^}]*)}")
    private val value = Regex("(?:^|,)\\s*(?:mValue|value)\\s*=\\s*([^,}]+)")
    private val type = Regex("(?:^|[,{])\\s*(?:mType|\\.?type)\\s*=\\s*([^,}]+)")
    private val name = Regex("(?:^|[,{])\\s*(?:mName|\\.?name)\\s*=\\s*([^,}]+)")
    private val hot = Regex("(?:mHotThrottlingThresholds|\\.?hotThrottlingThresholds)\\s*=\\s*\\[([^]]*)]")
    private val status = Regex("^Thermal Status:\\s*([0-6])$")

    fun parse(out: String): ThermalHalReader.HalData? {
        var liveTemperatures = false
        var recognized = false
        var thermalStatus: Int? = null
        val temps = linkedMapOf<Pair<Int, String>, HalTemp>()
        val nonTemperatureNames = linkedSetOf<String>()
        val thresholds = linkedMapOf<Pair<String, String>, ThermalThreshold>()
        out.lineSequence().forEach { line ->
            val text = line.trim()
            status.matchEntire(text)?.let {
                thermalStatus = it.groupValues[1].toInt()
                recognized = true
            }
            when {
                text == "Current temperatures from HAL:" -> { liveTemperatures = true; recognized = true }
                text.endsWith(":") -> liveTemperatures = false
                text == "HAL Ready: false" -> recognized = true
            }
            if (liveTemperatures) parseTemperature(text)?.let { sample ->
                if (ThermalSemantics.isTemperatureType(sample.type)) {
                    temps[sample.type to sample.name] = sample
                } else {
                    nonTemperatureNames += sample.name.lowercase()
                }
            }
            parseThreshold(text)?.let { thresholds[it.type to it.name] = it; recognized = true }
        }
        // A reused name with a real temperature type is ambiguous: retain that sysfs sensor.
        nonTemperatureNames.removeAll(temps.values.map { it.name.lowercase() }.toSet())
        return if (recognized) ThermalHalReader.HalData(
            thermalStatus, temps.values.toList(), thresholds.values.toList(), nonTemperatureNames,
        ) else null
    }

    private fun parseTemperature(text: String): HalTemp? {
        val body = temperature.find(text)?.groupValues?.get(1) ?: return null
        val typeId = type.find(body)?.groupValues?.get(1)?.let(ThermalSemantics::typeId) ?: return null
        val sensorName = name.find(body)?.groupValues?.get(1)?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        val celsius = value.find(body)?.groupValues?.get(1)?.trim()?.toDoubleOrNull()
        return HalTemp(sensorName, typeId, Units.safeTemp(celsius))
    }

    private fun parseThreshold(text: String): ThermalThreshold? {
        val values = hot.find(text)?.groupValues?.get(1)?.split(',') ?: return null
        val typeId = type.find(text)?.groupValues?.get(1)?.let(ThermalSemantics::typeId) ?: return null
        if (!ThermalSemantics.isTemperatureType(typeId)) return null
        val sensorName = name.find(text)?.groupValues?.get(1)?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        fun at(index: Int) = Units.safeTemp(values.getOrNull(index)?.trim()?.toDoubleOrNull())
        val severe = at(3)
        val shutdown = at(6)
        if (severe == null && shutdown == null) return null
        return ThermalThreshold(sensorName, ThermalSemantics.typeName(typeId), severe, shutdown)
    }
}

/** Failed reads retain a recent sample briefly, then become unavailable, using monotonic time. */
internal class ThermalHalCache(
    private val elapsedMillis: () -> Long = { System.nanoTime() / 1_000_000L },
    private val refreshAfterMs: Long = 5_000L,
    private val expireAfterMs: Long = 30_000L,
) {
    private data class Entry(val data: ThermalHalReader.HalData, val at: Long)
    @Volatile private var entry: Entry? = null

    fun current(): ThermalHalReader.HalData? = entry?.takeIf { elapsedMillis() - it.at <= expireAfterMs }?.data
    fun needsRefresh(): Boolean = entry?.let { elapsedMillis() - it.at >= refreshAfterMs } ?: true
    fun update(data: ThermalHalReader.HalData) { entry = Entry(data, elapsedMillis()) }
}
