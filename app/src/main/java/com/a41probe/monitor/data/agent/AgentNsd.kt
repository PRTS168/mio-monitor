package com.a41probe.monitor.data.agent

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import com.a41probe.monitor.data.remote.RemoteDeviceInfo

/** Registration owns its listeners and retries, including callbacks lost by the platform. */
class AgentNsd(context: Context) {
    private val nsd = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val handler = Handler(Looper.getMainLooper())
    private val retry = RegistrationRetry()
    private var generation = 0L
    private var wanted = false
    private var regListener: NsdManager.RegistrationListener? = null
    private var scheduled: Runnable? = null
    @Volatile var registered = false
        private set
    var onRegisteredChanged: ((Boolean) -> Unit)? = null

    private fun onMain(action: () -> Unit) {
        if (Looper.myLooper() == handler.looper) action() else handler.post { action() }
    }

    fun register(info: RemoteDeviceInfo, port: Int) = onMain {
        clear()
        wanted = true
        retry.reset()
        attempt(info, port, generation)
    }

    private fun attempt(info: RemoteDeviceInfo, port: Int, token: Long) {
        if (!wanted || token != generation) return
        retry.beginAttempt()
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(service: NsdServiceInfo) = onMain {
                if (regListener !== this || !wanted || token != generation) return@onMain
                scheduled?.let { handler.removeCallbacks(it) }
                scheduled = null
                registered = true
                retry.reset()
                onRegisteredChanged?.invoke(true)
            }
            override fun onRegistrationFailed(service: NsdServiceInfo, code: Int) = onMain {
                failed(this, info, port, token)
            }
            override fun onServiceUnregistered(service: NsdServiceInfo) = onMain {
                if (regListener === this) failed(this, info, port, token)
            }
            override fun onUnregistrationFailed(service: NsdServiceInfo, code: Int) {}
        }
        regListener = listener
        val timeout = Runnable { failed(listener, info, port, token) }
        scheduled = timeout
        handler.postDelayed(timeout, 5_000L)
        runCatching {
            val service = NsdServiceInfo().apply {
                serviceName = info.model.ifBlank { "Mio" } + "-" + port
                serviceType = SERVICE_TYPE
                setPort(port)
                setAttribute("name", info.name)
                setAttribute("model", info.model)
                setAttribute("brand", info.brand)
                setAttribute("soc", info.soc)
                setAttribute("appVer", info.appVer)
                setAttribute("priv", info.priv.tag)
            }
            nsd.registerService(service, NsdManager.PROTOCOL_DNS_SD, listener)
        }.onFailure { failed(listener, info, port, token) }
    }

    private fun failed(owner: NsdManager.RegistrationListener, info: RemoteDeviceInfo, port: Int, token: Long) {
        if (regListener !== owner || !wanted || generation != token) return
        regListener = null // Invalidate before unregister callbacks can arrive.
        scheduled?.let { handler.removeCallbacks(it) }
        registered = false
        onRegisteredChanged?.invoke(false)
        runCatching { nsd.unregisterService(owner) }
        val delay = retry.nextDelayMs() ?: run { scheduled = null; return }
        val task = Runnable { attempt(info, port, token) }
        scheduled = task
        handler.postDelayed(task, delay)
    }

    private fun clear() {
        wanted = false
        generation++
        scheduled?.let { handler.removeCallbacks(it) }
        scheduled = null
        val old = regListener
        regListener = null
        registered = false
        onRegisteredChanged?.invoke(false)
        if (old != null) runCatching { nsd.unregisterService(old) }
    }

    fun unregister() = onMain { clear() }

    companion object { const val SERVICE_TYPE = "_mio._tcp." }
}
