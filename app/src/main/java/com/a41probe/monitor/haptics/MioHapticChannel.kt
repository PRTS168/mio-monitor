package com.a41probe.monitor.haptics

import android.app.Activity
import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.HapticFeedbackConstants
import com.a41probe.monitor.data.AppPreferences
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Dedicated add-to-app path; does not depend on Flutter's decor-view feedback. */
class MioHapticChannel(private val activity: Activity) {
    private var channel: MethodChannel? = null
    private var foreground = false
    private val dispatcher = HapticDispatcher(AndroidHapticBackend(activity), SystemClock::uptimeMillis)

    fun attach(messenger: BinaryMessenger) {
        channel?.setMethodCallHandler(null)
        channel = MethodChannel(messenger, CHANNEL).also { next ->
            next.setMethodCallHandler { call, result ->
                if (call.method != "pulse") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                // Feedback is best effort: never send a platform error to an action.
                try {
                    val type = (call.arguments as? Map<*, *>)?.get("type") as? String
                    dispatcher.pulse(
                        HapticPulse.fromFlutterType(type),
                        appEnabled = AppPreferences.all(activity)["hapticFeedback"] != false,
                        systemEnabled = systemFeedbackEnabled(),
                        foreground = foreground && activity.hasWindowFocus(),
                    )
                } catch (_: Exception) {
                    // A missing service/permission or unavailable setting is harmless.
                } catch (_: LinkageError) {
                    // Keep devices with incomplete vendor APIs usable.
                }
                result.success(null)
            }
        }
    }

    fun onForeground() { foreground = true }
    fun onBackground() { foreground = false }

    fun dispose() {
        foreground = false
        channel?.setMethodCallHandler(null)
        channel = null
    }

    @Suppress("DEPRECATION")
    private fun systemFeedbackEnabled(): Boolean = try {
        Settings.System.getInt(
            activity.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1,
        ) != 0
    } catch (_: Exception) {
        // Native TOUCH/SONIFICATION attributes still apply the system's policy.
        true
    }

    companion object { const val CHANNEL = "com.a41probe.monitor/haptics" }
}

private class AndroidHapticBackend(private val activity: Activity) : HapticBackend {
    override val sdkInt: Int get() = Build.VERSION.SDK_INT
    private val vibrator: Vibrator? by lazy {
        if (Build.VERSION.SDK_INT >= 31) {
            activity.getSystemService(VibratorManager::class.java)?.defaultVibrator
                ?: legacyVibrator()
        } else {
            legacyVibrator()
        }
    }

    @Suppress("DEPRECATION")
    private fun legacyVibrator() = activity.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator

    override fun hasVibrator(): Boolean = vibrator?.hasVibrator() == true

    override fun predefined(pulse: HapticPulse): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        val device = vibrator ?: return false
        val effectId = when (pulse) {
            HapticPulse.SELECTION -> VibrationEffect.EFFECT_TICK
            HapticPulse.TAP -> VibrationEffect.EFFECT_CLICK
            HapticPulse.CONFIRM, HapticPulse.LONG_PRESS -> VibrationEffect.EFFECT_HEAVY_CLICK
            HapticPulse.WARNING -> VibrationEffect.EFFECT_DOUBLE_CLICK
        }
        if (Build.VERSION.SDK_INT >= 30 &&
            device.areEffectsSupported(effectId).firstOrNull() == Vibrator.VIBRATION_EFFECT_SUPPORT_NO
        ) return false
        vibrate(device, VibrationEffect.createPredefined(effectId))
        return true
    }

    @Suppress("DEPRECATION")
    override fun oneShot(pulse: HapticPulse): Boolean {
        val device = vibrator ?: return false
        if (Build.VERSION.SDK_INT >= 26) {
            val amplitude = if (device.hasAmplitudeControl()) pulse.amplitude
                else VibrationEffect.DEFAULT_AMPLITUDE
            vibrate(device, VibrationEffect.createOneShot(pulse.durationMs, amplitude))
        } else {
            device.vibrate(pulse.durationMs, audioAttributes())
        }
        return true
    }

    override fun viewFeedback(pulse: HapticPulse): Boolean {
        val constant = when (pulse) {
            HapticPulse.SELECTION -> HapticFeedbackConstants.CLOCK_TICK
            HapticPulse.TAP -> HapticFeedbackConstants.VIRTUAL_KEY
            HapticPulse.CONFIRM -> HapticFeedbackConstants.KEYBOARD_TAP
            HapticPulse.WARNING, HapticPulse.LONG_PRESS -> HapticFeedbackConstants.LONG_PRESS
        }
        // No IGNORE_GLOBAL_SETTING / IGNORE_VIEW_SETTING flags.
        return activity.window.decorView.performHapticFeedback(constant)
    }

    @Suppress("DEPRECATION")
    private fun vibrate(device: Vibrator, effect: VibrationEffect) {
        if (Build.VERSION.SDK_INT >= 33) {
            device.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        } else {
            device.vibrate(effect, audioAttributes())
        }
    }

    private fun audioAttributes() = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
}
