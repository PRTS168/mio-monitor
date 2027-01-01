package com.a41probe.monitor.data.agent

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.selects.select

internal data class OutboundFrame(val json: String, val terminal: Boolean = false)

/** Snapshots coalesce; the separate terminal slot cannot be dropped by a full queue. */
internal class TelemetryOutbox {
    private val snapshots = Channel<String>(Channel.CONFLATED)
    private val terminal = CompletableDeferred<String>()

    fun offerSnapshot(json: String) {
        if (!terminal.isCompleted) snapshots.trySend(json)
    }
    fun finish(json: String) { terminal.complete(json) }
    fun close() { snapshots.cancel() }
    suspend fun next(): OutboundFrame? = select {
        // Biased select gives a queued bye priority over any obsolete snapshot.
        terminal.onAwait { OutboundFrame(it, terminal = true) }
        snapshots.onReceiveCatching { it.getOrNull()?.let { value -> OutboundFrame(value) } }
    }
}

/** One deadline covers all peers; cancellation still releases every blocked socket. */
internal suspend fun awaitClientShutdown(
    finished: List<Deferred<Unit>>,
    timeoutMs: Long = 500L,
    closeSockets: () -> Unit,
) {
    try {
        withTimeoutOrNull(timeoutMs) { finished.forEach { it.await() } }
    } finally {
        closeSockets()
    }
}
