package com.a41probe.monitor.data

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.ContextCompat
import com.a41probe.monitor.data.agent.AgentService
import com.a41probe.monitor.data.agent.AgentState
import com.a41probe.monitor.data.monitor.MonitorRepository
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Flutter（UI 层，prism_ui）↔ Kotlin（硬件采集/Shizuku/Root/局域网服务）桥接层。
 *
 * - MethodChannel: `com.a41probe.monitor/native`（请求-响应）
 * - EventChannel:  `com.a41probe.monitor/events`（持续推送 frame / remote / agent / prefs 事件）
 *
 * 所有跨桥 Map/List 中绝不放入 Float（StandardMessageCodec 只收 Double）或 JSONObject.NULL。
 */
class MioBridge(private val activity: Activity) {
    companion object {
        const val METHOD_CHANNEL = "com.a41probe.monitor/native"
        const val EVENT_CHANNEL = "com.a41probe.monitor/events"
        private const val CSV_REQUEST_CODE = 4102
    }

    val telemetry = TelemetryEngine(activity)
    private val appContext: Context = activity.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var eventSink: EventChannel.EventSink? = null
    private var forwardJobs: List<Job> = emptyList()
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var disposed = false

    @Volatile private var pendingStartAgentAfterPermission = false
    private class CsvRequest(val result: MethodChannel.Result) {
        var document: CsvExporter.Document? = null
        var writing = false
    }
    private var pendingCsv: CsvRequest? = null

    fun attach(messenger: BinaryMessenger) {
        AppPreferences.init(appContext)
        telemetry.listener = ::emit
        telemetry.start()

        val mc = MethodChannel(messenger, METHOD_CHANNEL)
        mc.setMethodCallHandler { call, result ->
            handleMethod(call.method, call.arguments, result)
        }
        methodChannel = mc

        val ec = EventChannel(messenger, EVENT_CHANNEL)
        ec.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
                startForwarding()
                emit("frame", telemetry.frameMap())
                emit("prefs", AppPreferences.all(appContext))
                emit("remote", currentRemoteMap())
                emit("agent", BridgeCodec.agentState())
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
                forwardJobs.forEach { it.cancel() }
                forwardJobs = emptyList()
                telemetry.setSensorsActive(false)
            }
        })
        eventChannel = ec
    }

    private fun startForwarding() {
        forwardJobs.forEach { it.cancel() }
        forwardJobs = listOf(
            scope.launch {
                combine(
                    MonitorRepository.devices,
                    MonitorRepository.scanning,
                    AgentState.running, // 合并一个周期流触发检查，同时独立传值
                    kotlinx.coroutines.flow.flowOf(Unit),
                ) { devs, scanning, _, _ ->
                    BridgeCodec.remoteState(
                        devs, scanning,
                        MonitorRepository.autoConnect, MonitorRepository.autoReconnect,
                    )
                }.collect { map -> emit("remote", map) }
            },
            scope.launch {
                combine(
                    AgentState.running,
                    AgentState.port,
                    AgentState.clients,
                    AgentState.priv,
                    AgentState.startedAt,
                ) { _, _, _, _, _ -> BridgeCodec.agentState() }.collect { map -> emit("agent", map) }
            },
        )
    }

    private fun currentRemoteMap(): Map<String, Any?> = BridgeCodec.remoteState(
        MonitorRepository.devices.value,
        MonitorRepository.scanning.value,
        MonitorRepository.autoConnect,
        MonitorRepository.autoReconnect,
    )

    private fun emit(type: String, data: Any?) {
        if (disposed) return
        mainHandler.post {
            if (!disposed) runCatching { eventSink?.success(mapOf("type" to type, "data" to data)) }
        }
    }

    fun onForeground() {
        telemetry.setBackground(false)
        telemetry.refreshShizuku()
        telemetry.quickRefresh()
    }

    fun onBackground() {
        telemetry.setBackground(true)
    }

    fun onNewIntentForBridge() {
        telemetry.refreshShizuku()
    }

    private fun launchShizukuApp(): String {
        val pm = appContext.packageManager
        val intent = pm.getLaunchIntentForPackage("moe.shizuku.privileged.api")
            ?: pm.getLaunchIntentForPackage("moe.shizuku.privileged.api.delegate")
        return when {
            intent != null -> {
                try {
                    activity.startActivity(intent)
                    "已打开 Shizuku"
                } catch (e: Exception) { "无法打开 Shizuku: ${e.message}" }
            }
            ShizukuBridge.active -> "Shizuku 服务正在运行中"
            else -> "未安装 Shizuku，可在官网或酷安搜索下载 Shizuku"
        }
    }

    private fun openUrl(url: String): Boolean = try {
        val i = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(i)
        true
    } catch (e: Exception) { false }

    private fun requestBatteryWhitelist(): String {
        val pkgUri = Uri.parse("package:${appContext.packageName}")
        try {
            if (Build.VERSION.SDK_INT >= 23) {
                val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, pkgUri)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                activity.startActivity(i)
                return "请在系统弹窗中允许 Mio 澪 忽略电池优化"
            }
        } catch (_: Throwable) {}
        return try {
            val i = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            activity.startActivity(i)
            "已跳转到电池优化设置页，请手动允许 Mio 澪"
        } catch (_: Throwable) {
            val ok = BrandKeepAlive.launch(appContext, BrandKeepAlive.items(appContext).first())
            if (ok) "已打开后台运行设置页" else "无法打开系统设置页"
        }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        return if (Build.VERSION.SDK_INT >= 23) {
            runCatching {
                val pm = appContext.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                pm.isIgnoringBatteryOptimizations(appContext.packageName)
            }.getOrDefault(false)
        } else true
    }

    private fun notifGranted(): Boolean {
        return if (Build.VERSION.SDK_INT >= 33) {
            ContextCompat.checkSelfPermission(appContext, Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else true
    }

    private fun handleMethod(method: String, args: Any?, result: MethodChannel.Result) {
        when (method) {
            "getBootstrap" -> {
                scope.launch {
                    val info = withContext(Dispatchers.IO) { DeviceInfoReader.map(appContext) }
                    val bm = linkedMapOf<String, Any?>(
                        "device" to info,
                        "prefs" to AppPreferences.all(appContext),
                        "frame" to telemetry.frameMap(),
                        "remote" to currentRemoteMap(),
                        "agent" to BridgeCodec.agentState(),
                        "batteryWhitelisted" to isIgnoringBatteryOptimizations(),
                        "notificationGranted" to notifGranted(),
                        "keepAlive" to BrandKeepAlive.items(appContext).map { item ->
                            linkedMapOf<String, Any?>(
                                "id" to item.id, "title" to item.title, "sub" to item.sub,
                                "button" to item.button,
                            )
                        },
                        "recentLockTip" to BrandKeepAlive.RECENT_LOCK_TIP,
                    )
                    result.success(bm)
                }
            }
            "getSnapshot" -> result.success(telemetry.frameMap())
            "quickRefresh" -> { telemetry.quickRefresh(); result.success(true) }
            "forceRefresh" -> {
                scope.launch {
                    try {
                        result.success(telemetry.forceRefresh())
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        result.error("COLLECTION_FAILED", e.message ?: "采集失败，请重试", null)
                    }
                }
            }
            "refreshShizuku" -> { telemetry.refreshShizuku(); result.success(true) }
            "requestShizukuPermission" -> {
                scope.launch {
                    withContext(Dispatchers.IO) { runCatching { ShizukuBridge.refresh() } }
                    runCatching { ShizukuBridge.requestPermission() }
                    delay(500)
                    telemetry.refreshShizuku()
                    result.success(true)
                }
            }
            "oneClickAuth" -> {
                scope.launch {
                    val msg = telemetry.oneClickAuth()
                    result.success(msg)
                }
            }
            "launchShizuku" -> result.success(launchShizukuApp())
            "openUrl" -> {
                val url = args as? String ?: ""
                result.success(openUrl(url))
            }
            "setPreference" -> {
                val map = args as? Map<*, *>
                val key = map?.get("key") as? String ?: ""
                val value = map?.get("value")
                val next = AppPreferences.set(appContext, key, value)
                emit("prefs", next)
                result.success(next)
            }
            "setSensorsActive" -> {
                val active = (args as? Boolean) ?: false
                telemetry.setSensorsActive(active)
                result.success(true)
            }
            "getTimeInState" -> {
                val core = (args as? Number)?.toInt() ?: 0
                scope.launch {
                    val rows = withContext(Dispatchers.IO) { CpuReader.timeInState(core) }
                    result.success(rows.map { (mhz, frac) ->
                        linkedMapOf<String, Any?>("freqMHz" to mhz, "ratio" to frac.toDouble())
                    })
                }
            }
            "getSensorsList" -> {
                scope.launch {
                    val list = withContext(Dispatchers.IO) { telemetry.sensorsList() }
                    result.success(list)
                }
            }
            "exportCsv" -> {
                exportCsv(result)
            }
            "requestBatteryWhitelist" -> result.success(requestBatteryWhitelist())
            "isBatteryWhitelisted" -> result.success(isIgnoringBatteryOptimizations())
            "launchBrandKeepAlive" -> {
                val id = args as? String
                val item = BrandKeepAlive.items(appContext).firstOrNull { it.id == id }
                    ?: BrandKeepAlive.items(appContext).first()
                result.success(BrandKeepAlive.launch(appContext, item))
            }
            "startMonitorScan" -> { MonitorRepository.start(appContext); result.success(currentRemoteMap()) }
            "stopMonitorScan" -> { MonitorRepository.stopDiscovery(); result.success(currentRemoteMap()) }
            "setMonitorAutoConnect" -> {
                MonitorRepository.updateAutoConnect((args as? Boolean) ?: true)
                val map = currentRemoteMap()
                emit("remote", map)
                result.success(map)
            }
            "setMonitorAutoReconnect" -> {
                MonitorRepository.updateAutoReconnect((args as? Boolean) ?: true)
                val map = currentRemoteMap()
                emit("remote", map)
                result.success(map)
            }
            "manualAddDevice" -> {
                val map = args as? Map<*, *>
                val host = (map?.get("host") as? String)?.trim().orEmpty()
                val port = (map?.get("port") as? Number)?.toInt() ?: 45810
                val key = MonitorRepository.manualAdd(host, port)
                emit("remote", currentRemoteMap())
                result.success(key)
            }
            "removeDevice" -> {
                val key = args as? String ?: ""
                MonitorRepository.remove(key)
                emit("remote", currentRemoteMap())
                result.success(true)
            }
            "connectDevice" -> {
                val key = args as? String ?: ""
                MonitorRepository.connect(key)
                emit("remote", currentRemoteMap())
                result.success(true)
            }
            "startAgent" -> {
                if (!notifGranted() && Build.VERSION.SDK_INT >= 33) {
                    pendingStartAgentAfterPermission = true
                    activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4101)
                    // 前台服务本身无需通知权限也可运行（通知不在抽屉显示，但服务会工作）
                    AgentService.start(appContext)
                    result.success("已请求通知权限并启动被监控服务")
                } else {
                    AgentService.start(appContext)
                    result.success("被监控服务启动中")
                }
            }
            "stopAgent" -> { AgentService.stop(appContext); result.success("被监控服务已停止") }
            "setAgentKeepAwake" -> {
                val v = (args as? Boolean) ?: false
                appContext.getSharedPreferences(AgentService.PREFS, Context.MODE_PRIVATE)
                    .edit().putBoolean(AgentService.KEY_KEEP_AWAKE, v).apply()
                if (AgentState.running.value) {
                    AgentService.updateLocks(appContext)
                }
                result.success(true)
            }
            "getAgentPrefs" -> {
                val sp = appContext.getSharedPreferences(AgentService.PREFS, Context.MODE_PRIVATE)
                result.success(linkedMapOf(
                    "keepAwake" to sp.getBoolean(AgentService.KEY_KEEP_AWAKE, false),
                    "batteryWhitelisted" to isIgnoringBatteryOptimizations(),
                    "notificationGranted" to notifGranted(),
                ))
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        if (disposed) return
        disposed = true
        pendingCsv?.let { request ->
            pendingCsv = null
            runCatching { request.result.error("BRIDGE_DISPOSED", "导出已取消：页面已关闭", null) }
        }
        forwardJobs.forEach { it.cancel() }
        forwardJobs = emptyList()
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null
        telemetry.listener = null
        telemetry.dispose()
        scope.cancel()
    }

    private fun exportCsv(result: MethodChannel.Result) {
        if (pendingCsv != null) {
            result.success("正在导出中，请稍候")
            return
        }
        val request = CsvRequest(result)
        pendingCsv = request
        scope.launch {
            try {
                val document = withContext(Dispatchers.IO) {
                    CsvExporter.prepare(appContext, telemetry.snapshot)
                }
                if (disposed || pendingCsv !== request) return@launch
                request.document = document
                if (Build.VERSION.SDK_INT >= 29) {
                    val message = withContext(Dispatchers.IO) {
                        CsvExporter.writeToDownloads(appContext, document.name, document.content)
                    }
                    finishCsv(request, message)
                } else {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "text/csv"
                        putExtra(Intent.EXTRA_TITLE, document.name)
                    }
                    @Suppress("DEPRECATION")
                    activity.startActivityForResult(intent, CSV_REQUEST_CODE)
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: ActivityNotFoundException) {
                finishCsv(request, "导出失败：没有可用的系统文件选择器")
            } catch (e: Exception) {
                finishCsv(request, "导出失败：${e.message ?: "无法准备文件"}")
            }
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != CSV_REQUEST_CODE) return false
        val request = pendingCsv ?: return true
        if (request.writing) return true
        if (resultCode != Activity.RESULT_OK) {
            finishCsv(request, "已取消导出")
            return true
        }
        val uri = data?.data
        val document = request.document
        if (uri == null || document == null) {
            finishCsv(request, "导出失败：未取得保存位置")
            return true
        }
        // Clear the prepared document so a duplicated activity result cannot write twice.
        request.document = null
        request.writing = true
        scope.launch {
            val message = withContext(Dispatchers.IO) {
                runCatching {
                    appContext.contentResolver.openOutputStream(uri, "wt")?.use { stream ->
                        stream.write(document.content.toByteArray(Charsets.UTF_8))
                    } ?: error("无法打开保存位置")
                    "已导出：${document.name}"
                }.getOrElse { "导出失败：${it.message}" }
            }
            finishCsv(request, message)
        }
        return true
    }

    private fun finishCsv(request: CsvRequest, message: String) {
        if (pendingCsv !== request) return
        pendingCsv = null
        if (!disposed) request.result.success(message)
    }
}
