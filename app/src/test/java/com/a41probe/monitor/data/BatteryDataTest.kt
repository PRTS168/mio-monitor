package com.a41probe.monitor.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BatteryDataTest {
    private val charging = BatteryData(
        status = "Charging", voltage = 4.0, currentA = 1.0,
        inputVoltV = 9.0, inputCurA = 2.0,
    )

    @Test fun chargingUsesValidInputPowerAndDischargingRejectsResidualInputReadings() {
        assertEquals(18.0, charging.uiPowerW)
        val discharging = charging.copy(status = "Discharging", currentA = -1.0)
        assertEquals(18.0, discharging.inputPowerW)
        assertNull(discharging.effectiveInputPowerW)
        assertEquals(4.0, discharging.uiPowerW)
    }

    @Test fun fullAndPausedChargingDoNotShowResidualAdapterPower() {
        assertEquals(0.0, charging.copy(status = "Full").uiPowerW)
        assertEquals(4.0, charging.copy(status = "Not charging").uiPowerW)
        assertNull(charging.copy(status = null, voltage = null).uiPowerW)
    }

    @Test fun invalidOrMissingInputFallsBackToBatteryPower() {
        assertEquals(4.0, charging.copy(inputCurA = null).uiPowerW)
        assertEquals(4.0, charging.copy(inputVoltV = 100.0).uiPowerW)
        assertEquals(0.2, charging.copy(currentA = 0.05).uiPowerW)
        assertNull(charging.copy(currentA = null).uiPowerW)
    }
}
