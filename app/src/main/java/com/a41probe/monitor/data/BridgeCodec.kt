package com.a41probe.monitor.data

import com.a41probe.monitor.data.agent.AgentState
import com.a41probe.monitor.data.monitor.DeviceEntry
import com.a41probe.monitor.data.remote.RemoteBattery
import com.a41probe.monitor.data.remote.RemoteDeviceInfo
import com.a41probe.monitor.data.remote.RemoteMem
import com.a41probe.monitor.data.remote.RemoteSnapshot

/**
 * 把原生数据模型转换为 Flutter StandardMessageCodec 原生支持的 Map/List 树。
 *
 * 严格注意：StandardMessageCodec 不支持 Float（仅支持 Double/Int/Long），也不认识 JSONObject.NULL，
 * 因此本文件所有浮点统一 `.toDouble()`，数组/集合统一转为不可变 `List<Any?>`，可空值保留 Kotlin `null`。
 */
object BridgeCodec {

    @JvmName("intListToAnyList")
    private fun List<Int?>?.toAnyList(): List<Any?> = this?.map { it } ?: emptyList()
    @JvmName("doubleListToAnyList")
    private fun List<Double?>?.toAnyList(): List<Any?> = this?.map { it } ?: emptyList()
    @JvmName("stringListToAnyList")
    private fun List<String>?.toAnyList(): List<Any?> = this?.map { it } ?: emptyList()

    fun battery(b: BatteryData): Map<String, Any?> = linkedMapOf(
        "capacity" to b.capacity,
        "voltage" to b.voltage,
        "currentA" to b.currentA,
        "powerW" to b.powerW,
        "tempC" to b.tempC,
        "tempBmC" to b.tempBmC,
        "tempBmRaw" to b.tempBmRaw,
        "tempRaw" to b.tempRaw,
        "chargeFull" to b.chargeFull,
        "chargeDesign" to b.chargeDesign,
        "cycleCount" to b.cycleCount,
        "health" to b.health,
        "status" to b.status,
        "tech" to b.tech,
        "chargeType" to b.chargeType,
        "inputVoltV" to b.inputVoltV,
        "inputCurA" to b.inputCurA,
        "voltageNowUv" to b.voltageNowUv,
        "currentNowUa" to b.currentNowUa,
        "powerNowUw" to b.powerNowUw,
        "chargeFullUah" to b.chargeFullUah,
        "chargeDesignUah" to b.chargeDesignUah,
        "inputVoltUv" to b.inputVoltUv,
        "inputCurUa" to b.inputCurUa,
        "voltageOcvV" to b.voltageOcvV,
        "voltageMaxV" to b.voltageMaxV,
        "chargeCounterUah" to b.chargeCounterUah,
        "chargeControlLimit" to b.chargeControlLimit,
        "chargeControlLimitMax" to b.chargeControlLimitMax,
        "maxChargingCurrentUa" to b.maxChargingCurrentUa,
        "maxChargingVoltageUv" to b.maxChargingVoltageUv,
        "ueventUsed" to b.ueventUsed,
        "state" to b.state.name,
        "healthPercent" to b.healthPercent,
        "isCharging" to b.isCharging,
        "isFull" to b.isFull,
        "isPlugged" to b.isPlugged,
        "currentDisplay" to b.currentDisplay,
        "powerDisplay" to b.powerDisplay,
        "powerCalcW" to b.powerCalcW,
        "powerShown" to b.powerShown,
        "inputPowerW" to b.inputPowerW,
        "effectiveInputPowerW" to b.effectiveInputPowerW,
        "uiPowerW" to b.uiPowerW,
        "chargeMode" to b.chargeMode,
    )

    fun gpu(g: GpuData): Map<String, Any?> = linkedMapOf(
        "busyPercent" to g.busyPercent,
        "freqMHz" to g.freqMHz,
        "freqState" to g.freqState.name,
        "temp0C" to g.temp0C,
        "temp1C" to g.temp1C,
        "tempState" to g.tempState.name,
        "freqRaw" to g.freqRaw,
        "freqNode" to g.freqNode,
    )

    fun mem(m: com.a41probe.monitor.data.MemInfo?): Map<String, Any?>? = m?.let {
        linkedMapOf(
            "totalKB" to it.totalKB,
            "freeKB" to it.freeKB,
            "availKB" to it.availKB,
            "cachedKB" to it.cachedKB,
            "swapTotalKB" to it.swapTotalKB,
            "swapFreeKB" to it.swapFreeKB,
            "totalGB" to it.totalGB,
            "availGB" to it.availGB,
            "usedPercent" to it.usedPercent,
            "swapUsedPercent" to it.swapUsedPercent,
            "swapUsedGB" to it.swapUsedGB,
            "swapTotalGB" to it.swapTotalGB,
        )
    }

    fun zone(z: ThermalZone): Map<String, Any?> = linkedMapOf(
        "id" to z.id,
        "name" to z.name,
        "tempC" to z.tempC,
        "tempSafe" to z.tempSafe,
        "tempMC" to z.tempMC,
        "state" to z.state.name,
        "priv" to z.priv.tag,
    )

    fun snapshot(
        s: Snapshot,
        lastSuccessAt: Long,
        isStale: Boolean,
        freqHist: List<List<Double>>,
        cpuTotalHist: List<Double>,
        busyHist: List<Double>,
        voltHist: List<Double>,
        curHist: List<Double>,
        powerHist: List<Double>,
        tempHist: List<Double>,
        gpuTempHist: List<Double>,
        liveSensors: Map<String, List<Double>>,
        shellMax: Map<String, Any?>?,
        cap24: List<Map<String, Any?>> = emptyList(),
    ): Map<String, Any?> {
        val maxThermal = s.maxThermal
        return linkedMapOf(
            "ts" to s.ts,
            "sampleMs" to s.sampleMs,
            "loadStr" to s.loadStr,
            "memTotalMB" to s.memTotalMB,
            "governor" to s.governor,
            "thermalStatus" to s.thermalStatus,
            "thermalStatusSource" to s.thermalStatusSource,
            "cpuTotalPercent" to s.cpuTotalPercent,
            "corePercent" to s.corePercent.toAnyList(),
            "shizukuActive" to s.shizukuActive,
            "shizukuServiceUp" to s.shizukuServiceUp,
            "shizukuAuthorized" to s.shizukuAuthorized,
            "rootAvailable" to s.rootAvailable,
            "isStale" to isStale,
            "lastSuccessAt" to lastSuccessAt,
            "battery" to battery(s.battery),
            "cores" to s.cores.map { c ->
                linkedMapOf<String, Any?>(
                    "index" to c.index,
                    "cluster" to c.cluster,
                    "clusterLabel" to c.clusterLabel,
                    "freqMHz" to c.freqMHz,
                    "maxMHz" to c.maxMHz,
                    "freqKHz" to c.freqKHz,
                    "maxKHz" to c.maxKHz,
                    "colorRole" to c.colorRole?.name,
                )
            },
            "gpu" to gpu(s.gpu),
            "mem" to mem(s.mem),
            "thermalAll" to s.thermalAll.map { zone(it) },
            "thermalTop" to s.thermalTop.map { zone(it) },
            "cooling" to s.cooling.map { c ->
                linkedMapOf<String, Any?>(
                    "id" to c.id, "name" to c.name, "cur" to c.cur, "max" to c.max,
                    "active" to c.active, "ratio" to c.ratio.toDouble(),
                )
            },
            "halTemps" to s.halTemps.map { h ->
                linkedMapOf<String, Any?>(
                    "name" to h.name, "type" to h.type, "typeLabel" to h.typeLabel, "tempC" to h.tempC,
                )
            },
            "thresholds" to s.thresholds.map { t ->
                linkedMapOf<String, Any?>(
                    "name" to t.name, "type" to t.type,
                    "throttleC" to t.throttleC, "shutdownC" to t.shutdownC,
                )
            },
            "maxThermal" to maxThermal?.let { zone(it) },
            "thermalAvg" to s.thermalAvg,
            "shellMax" to shellMax,
            "hist" to linkedMapOf<String, Any?>(
                "cpuTotal" to cpuTotalHist.map { it },
                "freq" to freqHist.map { row -> row.map { it } },
                "gpuBusy" to busyHist.map { it },
                "volt" to voltHist.map { it },
                "cur" to curHist.map { it },
                "power" to powerHist.map { it },
                "temp" to tempHist.map { it },
                "gpuTemp" to gpuTempHist.map { it },
            ),
            "liveSensors" to liveSensors,
            "cap24" to cap24,
        )
    }

    fun deviceInfo(i: RemoteDeviceInfo?): Map<String, Any?>? = i?.let {
        linkedMapOf(
            "name" to it.name, "brand" to it.brand, "model" to it.model,
            "device" to it.device, "manufacturer" to it.manufacturer,
            "android" to it.android, "sdk" to it.sdk, "kernel" to it.kernel,
            "soc" to it.soc, "appVer" to it.appVer,
            "priv" to it.priv.tag, "privLabel" to it.priv.label,
            "platform" to it.platform, "socName" to it.socName,
        )
    }

    private fun remoteBattery(b: RemoteBattery): Map<String, Any?> = linkedMapOf(
        "capacity" to b.capacity, "voltage" to b.voltage, "currentA" to b.currentA,
        "powerW" to b.powerW, "tempC" to b.tempC, "status" to b.status,
        "healthPercent" to b.healthPercent, "cycle" to b.cycle, "tech" to b.tech,
        "chargeMode" to b.chargeMode, "inputVoltV" to b.inputVoltV,
        "inputCurA" to b.inputCurA, "inputPowerW" to b.inputPowerW,
        "negotVoltV" to b.negotVoltV, "negotCurA" to b.negotCurA,
        "voltageMaxV" to b.voltageMaxV, "chargeCounterMah" to b.chargeCounterMah,
        "chargeControlLimit" to b.chargeControlLimit,
        "chargeControlLimitMax" to b.chargeControlLimitMax,
    )

    private fun remoteMem(m: RemoteMem): Map<String, Any?> = linkedMapOf(
        "totalGB" to m.totalGB, "availGB" to m.availGB, "usedPercent" to m.usedPercent,
        "swapUsedGB" to m.swapUsedGB, "swapTotalGB" to m.swapTotalGB,
    )

    fun remoteSnap(s: RemoteSnapshot?): Map<String, Any?>? = s?.let {
        linkedMapOf(
            "ts" to it.ts, "priv" to it.priv.tag, "privLabel" to it.priv.label,
            "cpuTotal" to it.cpuTotal,
            "coreBusy" to it.coreBusy.toAnyList(),
            "freqs" to it.freqs.toAnyList(),
            "maxFreqs" to it.maxFreqs.toAnyList(),
            "clusters" to it.clusters.toAnyList(),
            "governor" to it.governor,
            "gpuBusy" to it.gpuBusy, "gpuFreq" to it.gpuFreq, "gpuTemp" to it.gpuTemp,
            "thermalStatus" to it.thermalStatus,
            "hal" to it.hal.map { h -> linkedMapOf<String, Any?>("name" to h.name, "type" to h.type, "tempC" to h.tempC) },
            "cooling" to it.cooling.map { c -> linkedMapOf<String, Any?>("name" to c.name, "cur" to c.cur, "max" to c.max, "active" to c.active) },
            "battery" to remoteBattery(it.battery),
            "mem" to remoteMem(it.mem),
        )
    }

    fun remoteDevice(e: DeviceEntry): Map<String, Any?> = linkedMapOf(
        "key" to e.key, "host" to e.host, "port" to e.port,
        "serviceName" to e.serviceName, "state" to e.state.name,
        "latencyMs" to e.latencyMs, "source" to e.source.name, "log" to e.log,
        "info" to deviceInfo(e.info), "snap" to remoteSnap(e.snap),
    )

    fun remoteState(devices: List<DeviceEntry>, scanning: Boolean, autoConnect: Boolean, autoReconnect: Boolean): Map<String, Any?> =
        linkedMapOf(
            "devices" to devices.map { remoteDevice(it) },
            "scanning" to scanning,
            "autoConnect" to autoConnect,
            "autoReconnect" to autoReconnect,
        )

    fun agentState(): Map<String, Any?> = linkedMapOf(
        "running" to AgentState.running.value,
        "port" to AgentState.port.value,
        "startedAt" to AgentState.startedAt.value,
        "priv" to AgentState.priv.value.tag,
        "privLabel" to AgentState.priv.value.label,
        "clients" to AgentState.clients.value.map { linkedMapOf<String, Any?>("host" to it.host, "connectedAt" to it.connectedAt) },
        "info" to deviceInfo(AgentState.info.value),
    )
}
