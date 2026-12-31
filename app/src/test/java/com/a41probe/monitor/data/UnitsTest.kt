package com.a41probe.monitor.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UnitsTest {
    @Test fun normalizesBothFrequencyUnits() {
        assertEquals(2400, Units.cpuFreqMHz(2400))
        assertEquals(2400, Units.cpuFreqMHz(2_400_000L))
        assertEquals(100_000, Units.cpuFreqMHz(100_000L))
        assertEquals(100, Units.cpuFreqMHz(100_001L))
    }

    @Test fun rejectsMissingAndOverflowingFrequencies() {
        assertNull(Units.cpuFreqMHz(null as Int?))
        assertNull(Units.cpuFreqMHz(0))
        assertNull(Units.cpuFreqMHz(-1L))
        assertNull(Units.cpuFreqMHz(Long.MAX_VALUE))
        assertNull(Units.cpuFreqMHz((Int.MAX_VALUE.toLong() + 1) * 1000))
    }

    @Test fun normalizesBatteryInputsAndRejectsInvalidReadings() {
        assertEquals(Units.voltageV(4100), Units.voltageV(4_100_000))
        assertEquals(Units.currentA(1500), Units.currentA(1_500_000))
        assertNull(Units.currentA(0))
        assertNull(Units.safeVoltage(Double.NaN))
        assertNull(Units.safeTemp(-273.0))
        assertNull(Units.safePower(Double.POSITIVE_INFINITY))
        assertNull(Units.safeCurrent(-12.1))
    }
}
