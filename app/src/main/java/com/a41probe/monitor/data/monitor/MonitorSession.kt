package com.a41probe.monitor.data.monitor

import kotlinx.coroutines.Job
import java.net.Socket

/** Socket ownership starts before connect(), so cancellation wakes connecting I/O too. */
internal class MonitorSession(val key: String) {
    var job: Job? = null
    private var socket: Socket? = null
    private var cancelled = false

    @Synchronized fun attach(value: Socket): Boolean {
        if (cancelled) {
            runCatching { value.close() }
            return false
        }
        socket = value
        return true
    }
    @Synchronized fun detach(value: Socket) {
        if (socket === value) socket = null
        runCatching { value.close() }
    }
    @Synchronized fun cancel() {
        cancelled = true
        runCatching { socket?.close() }
        socket = null
        job?.cancel()
    }
}
