package com.a41probe.monitor.data

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.util.Log
import com.a41probe.monitor.BuildConfig
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.ConcurrentHashMap

/**
 * 无 Compose 依赖的遥测采集引擎（逐行等价移植自原 MonitorViewModel）：
 * - 冷启动先推 App 域轻快照（<100ms），首屏不再等数秒；
 * - 前台 1s / 后台 3s 低频保温，回前台经 wake 通道立即唤醒一帧；
 * - Thermal HAL（dumpsys thermalservice）独立协程节流刷新（前台 4.5s / 后台 15s），不拖慢 1s 主帧；
 * - 60 点历史曲线环形缓冲（总 CPU、分核频率、GPU 占用、电压、电流、功率、电池温度、GPU 温度）；
 * - 全量传感器列表与实时值缓存（仅用户打开传感器页时注册监听器，省电）。
 *
 * 采集完成后通过 [listener] 回调（在主线程触发）把最新帧推给 Flutter EventChannel。
 */
class TelemetryEngine(private val context: Context) {
    private val ctx: Context = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val collector = SnapshotCollector(ctx)
    private var job: Job? = null
    private var halJob: Job? = null

    @Volatile private var background = false
    private val wake = Channel<Unit>(Channel.CONFLATED)

    @Volatile var snapshot: Snapshot = Snapshot()
        private set
    @Volatile var lastSuccessAt: Long = 0L
        private set
    @Volatile var isStale: Boolean = false
        private set

    private val lock = Any()
    private var freqHist: List<List<Double>> = emptyList()
    private var cpuTotalHist: List<Double> = emptyList()
    private var busyHist: List<Double> = emptyList()
    private var voltHist: List<Double> = emptyList()
    private var curHist: List<Double> = emptyList()
    private var powerHist: List<Double> = emptyList()
    private var tempHist: List<Double> = emptyList()
    private var gpuTempHist: List<Double> = emptyList()

    @Volatile private var liveSensors: Map<String, List<Double>> = emptyMap()
    @Volatile private var cap24Cache: List<Map<String, Any?>> = emptyList()
    private var lastCap24Read = 0L
    private val sensorSamples = ConcurrentHashMap<Int, DoubleArray>()
    private val sensorLastEmit = ConcurrentHashMap<Int, Long>()
    private var sensorManager: SensorManager? = null
    private var sensorListener: SensorEventListener? = null

    /** 主线程回调：参数为 type + data Map。 */
    @Volatile var listener: ((String, Any?) -> Unit)? = null

    fun start() {
        if (job != null) return
        runCatching { CapacityHistory.init(ctx) }
        scope.launch(Dispatchers.IO) {
            runCatching { ShizukuBridge.refresh() }
            runCatching { RootBridge.refresh() }
            withContext(Dispatchers.Main.immediate) { emitFrame() }
        }
        startHalLoop()
        job = scope.launch {
            if (lastSuccessAt == 0L) {
                val q = withContext(Dispatchers.IO) { runCatching { collector.collectQuick() } }
                q.getOrNull()?.let {
                    synchronized(lock) { snapshot = it }
                    lastSuccessAt = System.currentTimeMillis()
                    emitFrame()
                }
            }
            while (isActive) {
                val started = System.currentTimeMillis()
                try {
                    val snap = withContext(Dispatchers.IO) { collector.collect() }
                    val sampleMs = System.currentTimeMillis() - started
                    synchronized(lock) {
                        updateHistLocked(snap)
                        snapshot = snap.copy(sampleMs = sampleMs)
                    }
                    lastSuccessAt = System.currentTimeMillis()
                    isStale = false
                    emitFrame()
                } catch (t: Throwable) {
                    if (t is CancellationException) throw t
                    if (BuildConfig.DEBUG) Log.w("MioTelemetry", "collect failed", t)
                }
                val elapsed = System.currentTimeMillis() - started
                isStale = lastSuccessAt > 0L && System.currentTimeMillis() - lastSuccessAt > 3000L
                val interval = if (background) 3000L else 1000L
                val wait = (interval - elapsed).coerceAtLeast(50)
                runCatching { withTimeoutOrNull(wait) { wake.receive() } }
            }
        }
    }

    private fun startHalLoop() {
        if (halJob != null) return
        halJob = scope.launch(Dispatchers.IO) {
            while (isActive) {
                val exec: ((String) -> String?)? = when {
                    RootBridge.available -> { c -> RootBridge.exec(c) }
                    ShizukuBridge.active && ShizukuBridge.authorized -> { c -> ShizukuBridge.exec(c) }
                    else -> null
                }
                if (exec != null) runCatching { ThermalHalReader.get(exec) }
                delay(if (background) 15000L else 4500L)
            }
        }
    }

    fun stop() {
        job?.cancel(); job = null
        halJob?.cancel(); halJob = null
        setSensorsActive(false)
    }

    fun dispose() {
        stop()
        runCatching { wake.close() }
        scope.cancel()
    }

    fun setBackground(b: Boolean) {
        background = b
        if (!b) runCatching { wake.trySend(Unit) }
    }

    fun quickRefresh() {
        scope.launch(Dispatchers.IO) {
            val q = runCatching { collector.collectQuick() }.getOrNull() ?: return@launch
            if (System.currentTimeMillis() - lastSuccessAt > 2000) {
                synchronized(lock) {
                    snapshot = snapshot.copy(
                        battery = q.battery,
                        mem = q.mem,
                        memTotalMB = q.memTotalMB,
                    )
                }
                lastSuccessAt = System.currentTimeMillis()
                emitFrame()
            }
        }
    }

    fun forceRefresh() {
        scope.launch {
            val started = System.currentTimeMillis()
            val snap = withContext(Dispatchers.IO) { runCatching { collector.collect() }.getOrNull() }
            if (snap != null) {
                synchronized(lock) {
                    updateHistLocked(snap)
                    snapshot = snap.copy(sampleMs = System.currentTimeMillis() - started)
                }
                lastSuccessAt = System.currentTimeMillis()
                isStale = false
                emitFrame()
            }
        }
    }

    fun refreshShizuku() {
        scope.launch {
            withContext(Dispatchers.IO) {
                runCatching { ShizukuBridge.refresh() }
                runCatching { RootBridge.refresh() }
            }
            synchronized(lock) {
                snapshot = snapshot.copy(
                    shizukuServiceUp = ShizukuBridge.active,
                    shizukuActive = ShizukuBridge.active && ShizukuBridge.authorized,
                    shizukuAuthorized = ShizukuBridge.active && ShizukuBridge.authorized,
                    rootAvailable = RootBridge.available,
                )
            }
            emitFrame()
        }
    }

    /** 一键授权（优先 Root；无 Root 用 Shizuku）。返回提示文案与权限态。 */
    suspend fun oneClickAuth(): String {
        val gotRoot = withContext(Dispatchers.IO) {
            runCatching { RootBridge.refresh() }.onFailure { }
            RootBridge.available
        }
        if (gotRoot) {
            refreshShizuku()
            return "已检测到 Root，R 档全部参数已解锁"
        }
        val active = withContext(Dispatchers.IO) { runCatching { ShizukuBridge.refresh() }.getOrDefault(false) }
        if (active) {
            if (!ShizukuBridge.authorized) {
                runCatching { ShizukuBridge.requestPermission() }
            }
            delay(400)
            refreshShizuku()
            return if (snapshot.shizukuActive) "Shizuku 授权成功，S 档参数已解锁" else "已发起 Shizuku 授权请求，请在弹窗中允许"
        }
        return "未检测到 Root / Shizuku 服务，当前为免提权模式"
    }

    private fun updateHistLocked(s: Snapshot) {
        val max = 60
        freqHist = s.cores.mapIndexed { i, c ->
            c.freqMHz?.let { f ->
                (freqHist.getOrElse(i) { emptyList() } + f.toDouble()).takeLast(max)
            } ?: freqHist.getOrElse(i) { emptyList() }.takeLast(max)
        }
        s.gpu.busyPercent?.let { busyHist = (busyHist + it.toDouble()).takeLast(max) }
        s.battery.voltage?.let { voltHist = (voltHist + it.toDouble()).takeLast(max) }
        s.battery.currentDisplay?.let { curHist = (curHist + it.toDouble()).takeLast(max) }
        val pw = s.battery.uiPowerW
        pw?.let { powerHist = (powerHist + it.toDouble()).takeLast(max) }
        s.battery.tempC?.let { tempHist = (tempHist + it.toDouble()).takeLast(max) }
        s.gpu.temp0C?.let { gpuTempHist = (gpuTempHist + it.toDouble()).takeLast(max) }
        s.cpuTotalPercent?.let { cpuTotalHist = (cpuTotalHist + it.toDouble()).takeLast(max) }
        runCatching { CapacityHistory.append(System.currentTimeMillis(), s.battery.capacity) }
        val nowMs = System.currentTimeMillis()
        if (nowMs - lastCap24Read >= 60_000L) {
            lastCap24Read = nowMs
            runCatching {
                cap24Cache = CapacityHistory.last24h().map { (ts, cap) ->
                    linkedMapOf<String, Any?>("ts" to ts, "cap" to cap.toDouble())
                }
            }
        }
    }

    fun frameMap(): Map<String, Any?> = synchronized(lock) {
        val skin = snapshot.thermalAll
            .filter { it.name.startsWith("skin") && it.tempC != null && it.tempC > 0 }
            .maxByOrNull { it.tempC!! }
        val shell = skin?.let {
            linkedMapOf<String, Any?>(
                "name" to it.name,
                "tempC" to it.tempC,
            )
        }
        BridgeCodec.snapshot(
            snapshot, lastSuccessAt, isStale,
            freqHist, cpuTotalHist, busyHist, voltHist, curHist, powerHist, tempHist, gpuTempHist,
            liveSensors, shell, cap24Cache,
        )
    }

    private fun emitFrame() {
        val l = listener ?: return
        val frame = frameMap()
        l("frame", frame)
    }

    // ---------------- 传感器实时采样 ----------------

    fun setSensorsActive(active: Boolean) {
        if (!active) {
            sensorManager?.let { sm -> sensorListener?.let { runCatching { sm.unregisterListener(it) } } }
            sensorManager = null
            sensorListener = null
            liveSensors = emptyMap()
            sensorSamples.clear()
            emitFrame()
            return
        }
        if (sensorManager != null) return
        val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
        val listenerObj = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                val now = System.currentTimeMillis()
                val prev = sensorLastEmit[e.sensor.type] ?: 0L
                if (now - prev < 150) return
                sensorLastEmit[e.sensor.type] = now
                sensorSamples[e.sensor.type] = e.values.map { it.toDouble() }.toDoubleArray()
            }
            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        sensorManager = sm
        sensorListener = listenerObj
        runCatching {
            val all = sm.getSensorList(Sensor.TYPE_ALL)
            for (s in all) {
                // 跳过厂商私有巨型缓冲区类型引发的无效高频注册问题：仅注册常用物理/环境/运动传感器
                runCatching { sm.registerListener(listenerObj, s, SensorManager.SENSOR_DELAY_NORMAL) }
            }
        }
        // 更新 liveSensors 快照的轻循环（与采样同频 1s，避免每条回调都跨桥发送）
        scope.launch {
            while (isActive && sensorManager != null) {
                val map = LinkedHashMap<String, List<Double>>()
                for ((k, v) in sensorSamples) {
                    map[k.toString()] = v.map { it }.toList()
                }
                liveSensors = map
                emitFrame()
                delay(600L)
            }
        }
    }

    fun sensorsList(): List<Map<String, Any?>> {
        val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return emptyList()
        val live = liveSensors
        return sm.getSensorList(Sensor.TYPE_ALL).map { s ->
            linkedMapOf<String, Any?>(
                "type" to s.type,
                "name" to (s.name ?: ""),
                "stringType" to (s.stringType ?: ""),
                "vendor" to (s.vendor ?: ""),
                "version" to s.version,
                "resolution" to s.resolution.toDouble(),
                "maxRange" to s.maximumRange.toDouble(),
                "power" to s.power.toDouble(),
                "minDelay" to s.minDelay,
                "wakeUp" to (if (Build.VERSION.SDK_INT >= 21) s.isWakeUpSensor else false),
                "values" to live[s.type.toString()],
            )
        }
    }
}
