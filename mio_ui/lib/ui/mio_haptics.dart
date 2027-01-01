import 'package:flutter/services.dart';

/// Central haptic vocabulary for Mio.
///
/// Keeps every deliberate vibration in one place, respects the in-app
/// "震动反馈" preference ([enabled]), swallows accidental duplicate pulses
/// inside [minGap], and never throws if the platform has no vibrator.
abstract final class MioHaptics {
  /// Toggled from `主题与外观 → 震动反馈`; defaults to on.
  static bool enabled = true;

  static const Duration minGap = Duration(milliseconds: 36);
  static DateTime? _lastAt;

  static Future<void> _fire(Future<void> Function() action) async {
    if (!enabled) return;
    final now = DateTime.now();
    final last = _lastAt;
    if (last != null && now.difference(last) < minGap) return;
    _lastAt = now;
    try {
      await action();
    } catch (_) {
      // Desktop / test hosts may not expose a haptic channel; stay silent.
    }
  }

  /// Navigation ticks: tabs, menu picks, sheets and segmented steps.
  static Future<void> selection() => _fire(HapticFeedback.selectionClick);

  /// Light confirmation for taps without a PressSurface underneath.
  static Future<void> tap() => _fire(HapticFeedback.lightImpact);

  /// Switches, option capsules and fold/unfold toggles.
  static Future<void> toggle() => _fire(HapticFeedback.lightImpact);

  /// Pull-to-refresh armed and other deliberate threshold crossings.
  static Future<void> refresh() => _fire(HapticFeedback.mediumImpact);

  /// Successful asynchronous completion (refresh, banner, export).
  static Future<void> success() => _fire(HapticFeedback.lightImpact);

  /// Dialog confirmation / primary action.
  static Future<void> confirm() => _fire(HapticFeedback.mediumImpact);

  /// Destructive confirmation and error banners.
  static Future<void> warning() => _fire(HapticFeedback.heavyImpact);

  /// Test seam: resets debounce state.
  static void resetForTest() {
    _lastAt = null;
    enabled = true;
  }
}
