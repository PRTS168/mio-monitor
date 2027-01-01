package com.a41probe.monitor.haptics

/** Platform-independent decision path, also exercised on the JVM. */
internal enum class HapticPulse(val durationMs: Long, val amplitude: Int) {
    SELECTION(12, 100), TAP(18, 125), CONFIRM(25, 155), WARNING(32, 190), LONG_PRESS(28, 170);

    companion object {
        fun fromFlutterType(type: String?): HapticPulse = when (type) {
            "HapticFeedbackType.selectionClick" -> SELECTION
            "HapticFeedbackType.lightImpact" -> TAP
            "HapticFeedbackType.mediumImpact" -> CONFIRM
            "HapticFeedbackType.heavyImpact" -> WARNING
            else -> LONG_PRESS
        }
    }
}

internal interface HapticBackend {
    val sdkInt: Int
    fun hasVibrator(): Boolean
    /** False includes an unsupported predefined effect and a rejected request. */
    fun predefined(pulse: HapticPulse): Boolean
    fun oneShot(pulse: HapticPulse): Boolean
    fun viewFeedback(pulse: HapticPulse): Boolean
}

internal enum class HapticDelivery { SUPPRESSED, PREDEFINED, ONE_SHOT, VIEW, UNAVAILABLE }

internal class HapticDispatcher(
    private val backend: HapticBackend,
    private val elapsedMillis: () -> Long,
) {
    private var lastAt: Long? = null

    fun pulse(
        pulse: HapticPulse,
        appEnabled: Boolean,
        systemEnabled: Boolean,
        foreground: Boolean,
    ): HapticDelivery {
        if (!appEnabled || !systemEnabled || !foreground) return HapticDelivery.SUPPRESSED
        val now = elapsedMillis()
        val previous = lastAt
        if (previous != null && now - previous in 0 until MIN_GAP_MS) {
            return HapticDelivery.SUPPRESSED
        }
        val hasVibrator = safely { backend.hasVibrator() }
        // A supported effect uses the hardware's tuned waveform. A short, bounded
        // pulse covers older/OEM implementations that silently drop View feedback.
        val delivery = when {
            hasVibrator && backend.sdkInt >= 29 && safely { backend.predefined(pulse) } ->
                HapticDelivery.PREDEFINED
            hasVibrator && safely { backend.oneShot(pulse) } -> HapticDelivery.ONE_SHOT
            safely { backend.viewFeedback(pulse) } -> HapticDelivery.VIEW
            else -> HapticDelivery.UNAVAILABLE
        }
        if (delivery != HapticDelivery.UNAVAILABLE) lastAt = now
        return delivery
    }

    private inline fun safely(action: () -> Boolean): Boolean = try {
        action()
    } catch (_: Exception) {
        false
    } catch (_: LinkageError) {
        // Vendor framework implementations may expose an API without its service.
        false
    }

    companion object { const val MIN_GAP_MS = 36L }
}
