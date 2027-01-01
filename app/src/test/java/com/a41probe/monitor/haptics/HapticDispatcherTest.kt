package com.a41probe.monitor.haptics

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class HapticDispatcherTest {
    private class Device(override val sdkInt: Int = 34) : HapticBackend {
        var vibrator = true
        var effect = true
        var oneShot = true
        var view = true
        var effectThrows = false
        var pulseThrows = false
        var serviceThrows = false
        val requests = mutableListOf<String>()
        override fun hasVibrator(): Boolean {
            if (serviceThrows) throw IllegalStateException("service unavailable")
            return vibrator
        }
        override fun predefined(pulse: HapticPulse): Boolean {
            requests += "effect:$pulse"
            if (effectThrows) throw IllegalArgumentException("unsupported effect")
            return effect
        }
        override fun oneShot(pulse: HapticPulse): Boolean {
            requests += "pulse:$pulse"
            if (pulseThrows) throw SecurityException("vibrator unavailable")
            return oneShot
        }
        override fun viewFeedback(pulse: HapticPulse): Boolean {
            requests += "view:$pulse"
            return view
        }
    }

    private fun HapticDispatcher.emit(
        app: Boolean = true, system: Boolean = true, foreground: Boolean = true,
    ) = pulse(HapticPulse.TAP, app, system, foreground)

    @Test fun appSystemAndBackgroundSwitchesPreventEveryBackend() {
        val device = Device()
        val dispatcher = HapticDispatcher(device) { 0 }
        assertEquals(HapticDelivery.SUPPRESSED, dispatcher.emit(app = false))
        assertEquals(HapticDelivery.SUPPRESSED, dispatcher.emit(system = false))
        assertEquals(HapticDelivery.SUPPRESSED, dispatcher.emit(foreground = false))
        assertTrue(device.requests.isEmpty())
    }

    @Test fun android14UsesVibratorEvenWhenVendorViewWouldReturnFalse() {
        val device = Device().apply { view = false }
        assertEquals(HapticDelivery.PREDEFINED, HapticDispatcher(device) { 0 }.emit())
        assertEquals(listOf("effect:TAP"), device.requests)
    }

    @Test fun unsupportedPresetFallsBackToBoundedPulseBeforeBrokenVendorView() {
        val device = Device().apply { effect = false; view = false }
        assertEquals(HapticDelivery.ONE_SHOT, HapticDispatcher(device) { 0 }.emit())
        assertEquals(listOf("effect:TAP", "pulse:TAP"), device.requests)
    }

    @Test fun rejectingPresetAlsoFallsBackToBoundedPulse() {
        val device = Device().apply { effectThrows = true }
        assertEquals(HapticDelivery.ONE_SHOT, HapticDispatcher(device) { 0 }.emit())
        assertEquals(listOf("effect:TAP", "pulse:TAP"), device.requests)
    }

    @Test fun oldAndroidNeverCallsNewPredefinedApi() {
        for (api in listOf(23, 26, 28)) {
            val device = Device(api)
            assertEquals(HapticDelivery.ONE_SHOT, HapticDispatcher(device) { 0 }.emit())
            assertEquals(listOf("pulse:TAP"), device.requests)
        }
    }

    @Test fun unavailableVibratorUsesViewSafely() {
        val device = Device().apply { vibrator = false }
        assertEquals(HapticDelivery.VIEW, HapticDispatcher(device) { 0 }.emit())
        assertEquals(listOf("view:TAP"), device.requests)
    }

    @Test fun brokenServiceAndMissingHardwareAreHarmless() {
        val device = Device().apply { serviceThrows = true; view = false }
        assertEquals(HapticDelivery.UNAVAILABLE, HapticDispatcher(device) { 0 }.emit())
        assertEquals(listOf("view:TAP"), device.requests)
    }

    @Test fun deniedVibratorStillAllowsSystemViewFeedback() {
        val device = Device().apply { effectThrows = true; pulseThrows = true }
        assertEquals(HapticDelivery.VIEW, HapticDispatcher(device) { 0 }.emit())
        assertEquals(listOf("effect:TAP", "pulse:TAP", "view:TAP"), device.requests)
    }

    @Test fun duplicateRequestsAreMergedAtMonotonicBoundary() {
        var now = 100L
        val device = Device()
        val dispatcher = HapticDispatcher(device) { now }
        assertEquals(HapticDelivery.PREDEFINED, dispatcher.emit())
        now += 35
        assertEquals(HapticDelivery.SUPPRESSED, dispatcher.emit())
        now += 1
        assertEquals(HapticDelivery.PREDEFINED, dispatcher.emit())
        assertEquals(2, device.requests.size)
    }

    @Test fun disabledRequestDoesNotConsumeNextEnabledFeedback() {
        val device = Device()
        val dispatcher = HapticDispatcher(device) { 0 }
        assertEquals(HapticDelivery.SUPPRESSED, dispatcher.emit(app = false))
        assertEquals(HapticDelivery.PREDEFINED, dispatcher.emit())
    }

    @Test fun flutterTypesStayDistinctAndFallbacksRemainShort() {
        assertEquals(HapticPulse.SELECTION, HapticPulse.fromFlutterType("HapticFeedbackType.selectionClick"))
        assertEquals(HapticPulse.TAP, HapticPulse.fromFlutterType("HapticFeedbackType.lightImpact"))
        assertEquals(HapticPulse.CONFIRM, HapticPulse.fromFlutterType("HapticFeedbackType.mediumImpact"))
        assertEquals(HapticPulse.WARNING, HapticPulse.fromFlutterType("HapticFeedbackType.heavyImpact"))
        assertEquals(HapticPulse.LONG_PRESS, HapticPulse.fromFlutterType(null))
        assertEquals(HapticPulse.LONG_PRESS, HapticPulse.fromFlutterType("future-effect"))
        assertTrue(HapticPulse.entries.all { it.durationMs in 1..35 && it.amplitude in 1..255 })
    }
}
