package com.a41probe.monitor.data

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class TelemetryPoliciesTest {
    @Test fun concurrentRefreshesWaitForOneCompleteSample() = runTest {
        val release = CompletableDeferred<Unit>()
        var calls = 0
        val sampler = CoalescingSampler(this) { calls++; release.await(); calls }
        val first = async { sampler.sample() }
        val second = async { sampler.sample() }
        runCurrent()
        assertEquals(1, calls)
        assertFalse(first.isCompleted)
        assertFalse(second.isCompleted)

        release.complete(Unit)
        assertEquals(1, first.await())
        assertEquals(1, second.await())
        assertEquals(2, sampler.sample())
    }

    @Test fun cancellingOneRefreshDoesNotCancelOtherWaiters() = runTest {
        val release = CompletableDeferred<Unit>()
        var calls = 0
        val sampler = CoalescingSampler(this) { calls++; release.await(); 42 }
        val first = async { sampler.sample() }
        val second = async { sampler.sample() }
        runCurrent()
        first.cancelAndJoin()
        assertFalse(second.isCompleted)
        release.complete(Unit)
        assertEquals(42, second.await())
        assertEquals(1, calls)
    }

    @Test fun failedSampleIsReportedAndNextRequestCanRetry() = runTest {
        var calls = 0
        val sampler = CoalescingSampler(this) {
            calls++
            check(calls > 1) { "collector unavailable" }
            42
        }
        val failure = runCatching { sampler.sample() }.exceptionOrNull()
        assertTrue(failure is IllegalStateException)
        assertEquals("collector unavailable", failure?.message)
        assertEquals(42, sampler.sample())
        assertEquals(2, calls)
    }

    @Test fun stoppingSamplerCancelsItsPendingCollection() = runTest {
        val release = CompletableDeferred<Unit>()
        val sampler = CoalescingSampler(this) { release.await(); 42 }
        val refresh = async { sampler.sample() }
        runCurrent()
        sampler.cancel()
        assertTrue(runCatching { refresh.await() }.exceptionOrNull() is CancellationException)
        release.complete(Unit)
        assertEquals(42, sampler.sample())
    }

    @Test fun completeSamplesAloneResetMonotonicFreshness() {
        var elapsed = 0L
        val freshness = SampleFreshness({ elapsed })
        elapsed = 3_001L
        assertTrue(freshness.isStale())
        freshness.completed()
        assertFalse(freshness.isStale())
        elapsed = 6_001L
        assertFalse(freshness.isStale())
        elapsed++
        assertTrue(freshness.isStale())
        assertEquals(3_001L, freshness.ageMs())
        freshness.completed()
        assertEquals(0L, freshness.ageMs())
    }

    @Test fun absentFrequencyIsCachedWithoutInsertingNullIntoConcurrentMap() {
        var elapsed = 0L
        var reads = 0
        val cache = CpuFrequencyCache({ elapsed })
        val missing = cache.read(0, 0) { reads++; null }
        assertNull(missing.raw)
        assertNull(missing.mhz)
        assertNull(cache.read(0, 0) { reads++; 2_400_000 }.mhz)
        assertEquals(1, reads)
        elapsed = 60_000L
        val available = cache.read(0, 0) { reads++; 2_400_000 }
        assertEquals(2_400_000, available.raw)
        assertEquals(2400, available.mhz)
        assertEquals(2, reads)
    }

    @Test fun normalBackgroundCadenceUsesItsLongerFreshnessBudget() {
        var elapsed = 0L
        val freshness = SampleFreshness({ elapsed })
        freshness.completed()
        elapsed = 3_500L
        assertTrue(freshness.isStale())
        assertFalse(freshness.isStale(9_000L))
        elapsed = 9_001L
        assertTrue(freshness.isStale(9_000L))
        freshness.completed()
        assertFalse(freshness.isStale(9_000L))
    }

    @Test fun permissionChangeRefreshesFrequencyAndZeroRawRemainsAvailableForExport() {
        val cache = CpuFrequencyCache({ 10L })
        assertNull(cache.read(0, 0) { null }.mhz)
        assertEquals(2400, cache.read(0, 1) { 2_400_000 }.mhz)
        val offline = cache.read(1, 0) { 0 }
        assertEquals(0, offline.raw)
        assertNull(offline.mhz)
    }

    @Test fun bulkFrequencyParserFindsTheCoreDirectoryRatherThanItsCpuParent() {
        assertEquals(0 to 1_689_600, TelemetryParsers.cpuFrequency(
            "/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq:1689600"))
        assertEquals(10 to 0, TelemetryParsers.cpuFrequency(
            "/sys/devices/system/cpu/cpu10/cpufreq/scaling_cur_freq:0"))
        assertNull(TelemetryParsers.cpuFrequency("/sys/devices/system/cpu/cpuX/cpufreq/scaling_cur_freq:42"))
        assertNull(TelemetryParsers.cpuFrequency("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq:invalid"))
    }

    @Test fun constantAndSlowlyWarmingThermalZonesRemainPresent() {
        repeat(120) { sample ->
            val steady = TelemetryParsers.thermalZone(0, "cpuss-0", 40_000, DataState.UNAVAILABLE)
            val warming = TelemetryParsers.thermalZone(1, "gpu-thermal", 40_000 + sample * 200, DataState.UNAVAILABLE)
            assertEquals(40.0, steady?.tempC)
            assertNotNull(warming)
            assertEquals(DataState.OK, warming?.state)
            assertEquals((40_000 + sample * 200) / 1000.0, warming?.tempC)
        }
    }

    @Test fun thermalFilteringPreservesSentinelNonTemperatureAndMissingReadSemantics() {
        assertNull(TelemetryParsers.thermalZone(0, "cpuss-0", -273_000, DataState.NEED_PRIV))
        assertNull(TelemetryParsers.thermalZone(1, "bcl-lvl0", 40_000, DataState.NEED_PRIV))
        val missing = TelemetryParsers.thermalZone(2, "cpuss-1", null, DataState.NEED_PRIV)
        assertNull(missing?.tempC)
        assertEquals(DataState.NEED_PRIV, missing?.state)
        val dirty = TelemetryParsers.thermalZone(3, "gpu", 999_000, DataState.UNAVAILABLE)
        assertNull(dirty?.tempC)
        assertEquals(999_000, dirty?.tempMC)
    }

    @Test fun sensorDemandSurvivesBackgroundAndCreatesOnlyOneSession() {
        var starts = 0
        var stops = 0
        val session = ForegroundSensorSession({ starts++; true }, { stops++ })
        session.setRequested(true)
        session.setRequested(true)
        assertEquals(1, starts)
        session.setBackground(true)
        assertEquals(1, stops)
        session.setBackground(false)
        session.setBackground(false)
        assertEquals(2, starts)
        session.setRequested(false)
        session.setBackground(true)
        session.setBackground(false)
        assertEquals(2, starts)
        assertEquals(2, stops)
    }

    @Test fun clearingSensorDemandInBackgroundPreventsUnwantedRestart() {
        var starts = 0
        var stops = 0
        val session = ForegroundSensorSession({ starts++; true }, { stops++ })
        session.setBackground(true)
        session.setRequested(true)
        assertEquals(0, starts)
        session.setRequested(false)
        session.setBackground(false)
        assertEquals(0, starts)
        assertEquals(0, stops)
    }
}
