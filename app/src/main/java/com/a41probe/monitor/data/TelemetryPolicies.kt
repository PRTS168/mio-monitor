package com.a41probe.monitor.data

import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** One in-flight operation shared by timer and explicit refresh requests. */
internal class CoalescingSampler<T>(
    private val scope: CoroutineScope,
    private val collect: suspend () -> T,
) {
    private val mutex = Mutex()
    @Volatile private var inFlight: Deferred<Result<T>>? = null

    fun cancel() { inFlight?.cancel() }

    suspend fun sample(): T {
        val pending = mutex.withLock {
            inFlight?.takeUnless { it.isCompleted } ?: scope.async {
                try {
                    Result.success(collect())
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (failure: Exception) {
                    Result.failure(failure)
                }
            }.also { inFlight = it }
        }
        // Cancelling one waiter must not cancel the shared engine-owned sample.
        return pending.await().getOrThrow()
    }
}

/** Only a complete sample advances freshness; wall-clock adjustments are irrelevant. */
internal class SampleFreshness(
    private val elapsedMillis: () -> Long,
    private val staleAfterMs: Long = 3_000L,
) {
    private val startedAt = elapsedMillis()
    @Volatile private var lastCompleteAt: Long? = null

    fun completed() { lastCompleteAt = elapsedMillis() }
    fun ageMs(): Long = (elapsedMillis() - (lastCompleteAt ?: startedAt)).coerceAtLeast(0L)
    fun isStale(thresholdMs: Long = staleAfterMs): Boolean = ageMs() > thresholdMs
}

/** A non-null entry can cache both a valid reading and a permission/missing-node miss. */
internal data class CpuFrequencyReading(val raw: Int?, val mhz: Int?, val readAt: Long, val access: Int)

internal class CpuFrequencyCache(
    private val elapsedMillis: () -> Long = { System.nanoTime() / 1_000_000L },
    private val lifetimeMs: Long = 60_000L,
) {
    private val entries = ConcurrentHashMap<Int, CpuFrequencyReading>()

    fun read(core: Int, access: Int, loadRaw: () -> Int?): CpuFrequencyReading {
        val now = elapsedMillis()
        return entries.compute(core) { _, previous ->
            if (previous != null && previous.access == access && now - previous.readAt < lifetimeMs) {
                previous
            } else {
                val raw = loadRaw()
                CpuFrequencyReading(raw, Units.cpuFreqMHz(raw), now, access)
            }
        }!!
    }
}

/** Page demand survives a background pause; releasing the page clears it. */
internal class ForegroundSensorSession(
    private val start: () -> Boolean,
    private val stop: () -> Unit,
) {
    private var requested = false
    private var background = false
    private var running = false

    fun setRequested(value: Boolean) { requested = value; reconcile() }
    fun setBackground(value: Boolean) { background = value; reconcile() }

    private fun reconcile() {
        if (requested && !background) {
            if (!running) running = start()
        } else if (running) {
            running = false
            stop()
        }
    }
}

internal object TelemetryParsers {
    private val coreFrequency = Regex("/cpu(\\d+)/cpufreq/scaling_cur_freq:(-?\\d+)\\s*$")

    fun cpuFrequency(line: String): Pair<Int, Int>? {
        val match = coreFrequency.find(line) ?: return null
        val core = match.groupValues[1].toIntOrNull() ?: return null
        val frequency = match.groupValues[2].toIntOrNull() ?: return null
        return core to frequency
    }

    fun thermalZone(
        id: Int, name: String, raw: Int?, unavailableState: DataState,
        privilege: Priv = Priv.SHIZUKU,
    ): ThermalZone? {
        if (ThermalSemantics.isElectricalZone(name)) return null
        if (raw != null && raw <= -200_000) return null
        val temperature = ThermalSemantics.milliCelsius(raw)
        // Constant or slowly changing values are valid temperatures, not evidence of failure.
        return ThermalZone(id, name, temperature,
            if (temperature != null) DataState.OK else unavailableState, privilege, raw)
    }
}
