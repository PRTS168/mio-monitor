package com.a41probe.monitor.data.monitor

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper

data class DiscoveredTarget(val serviceName: String, val host: String, val port: Int)

/** All platform callbacks and queue changes are serialized on the main looper. */
class MonitorNsdDiscovery(context: Context) {
    private val nsd = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val handler = Handler(Looper.getMainLooper())
    private val requests = ResolveQueue<NsdServiceInfo>()
    private var listener: NsdManager.DiscoveryListener? = null
    private var watchdog: Runnable? = null
    var onResolved: ((DiscoveredTarget) -> Unit)? = null
    var onLost: ((String) -> Unit)? = null
    var onScanningChanged: ((Boolean) -> Unit)? = null

    private fun onMain(action: () -> Unit) {
        if (Looper.myLooper() == handler.looper) action() else handler.post { action() }
    }

    fun start() = onMain {
        if (listener != null) return@onMain
        val epoch = requests.start()
        val current = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(type: String) = onMain {
                if (requests.active(epoch)) onScanningChanged?.invoke(true)
            }
            override fun onDiscoveryStopped(type: String) = onMain {
                if (requests.active(epoch)) endScan()
            }
            override fun onServiceFound(info: NsdServiceInfo) = onMain {
                requests.add(epoch, info.serviceName, info)
                pump()
            }
            override fun onServiceLost(info: NsdServiceInfo) = onMain {
                if (requests.lost(epoch, info.serviceName)) {
                    onLost?.invoke(info.serviceName)
                    pump()
                }
            }
            override fun onStartDiscoveryFailed(type: String, code: Int) = onMain {
                if (requests.active(epoch)) {
                    runCatching { nsd.stopServiceDiscovery(this) }
                    endScan()
                }
            }
            override fun onStopDiscoveryFailed(type: String, code: Int) {}
        }
        listener = current
        runCatching { nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, current) }
            .onFailure { endScan() }
    }

    private fun pump() {
        val request = requests.next() ?: return
        val timeout = Runnable {
            if (requests.finish(request)) {
                watchdog = null
                pump()
            }
        }
        watchdog = timeout
        handler.postDelayed(timeout, RESOLVE_TIMEOUT_MS)
        val resolver = object : NsdManager.ResolveListener {
            override fun onServiceResolved(info: NsdServiceInfo) = onMain {
                if (!requests.current(request)) return@onMain
                val deliver = requests.present(request)
                handler.removeCallbacks(timeout)
                watchdog = null
                requests.finish(request)
                val host = info.host?.hostAddress
                if (deliver && host != null && info.port in 1..65535) {
                    onResolved?.invoke(DiscoveredTarget(info.serviceName, host, info.port))
                }
                pump()
            }
            override fun onResolveFailed(info: NsdServiceInfo, code: Int) = onMain {
                if (!requests.finish(request, retry = code == NsdManager.FAILURE_INTERNAL_ERROR)) return@onMain
                handler.removeCallbacks(timeout)
                watchdog = null
                // Post the next attempt so a synchronous platform failure cannot recurse.
                handler.post { pump() }
            }
        }
        runCatching { nsd.resolveService(request.value, resolver) }.onFailure {
            if (requests.finish(request)) {
                handler.removeCallbacks(timeout)
                watchdog = null
                handler.post { pump() }
            }
        }
    }

    private fun endScan() {
        requests.stop()
        watchdog?.let { handler.removeCallbacks(it) }
        watchdog = null
        listener = null
        onScanningChanged?.invoke(false)
    }

    fun stop() = onMain {
        val old = listener
        endScan() // Invalidate before asking Android to stop; its callbacks may be late.
        if (old != null) runCatching { nsd.stopServiceDiscovery(old) }
    }

    companion object {
        const val SERVICE_TYPE = "_mio._tcp."
        private const val RESOLVE_TIMEOUT_MS = 5_000L
    }
}
