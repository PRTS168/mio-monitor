import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Deliberate interaction feedback, shared with unmodified Prism controls.
abstract final class MioHaptics {
  static bool enabled = true;
  static const Duration minGap = Duration(milliseconds: 36);
  static const MethodChannel nativeChannel = MethodChannel(
    'com.a41probe.monitor/haptics',
  );
  static final Stopwatch _clock = Stopwatch()..start();
  static Duration Function() _elapsed = () => _clock.elapsed;
  static Duration? _lastAt;
  static _PendingPulse? _pending;
  static final Object _platformEmission = Object();

  /// Prevents routing an app pulse twice when it reaches the platform messenger.
  static bool get isEmittingPlatformPulse =>
      Zone.current[_platformEmission] == true;

  /// Combine one interaction's feedback before emitting its strongest pulse.
  static Future<void> routePlatformPulse(
    String? nativeType,
    Future<void> Function() emit,
  ) {
    if (!enabled) return Future<void>.value();
    final pending = _pending;
    if (pending == null) {
      _pending = _PendingPulse(nativeType, emit);
      scheduleMicrotask(_flush);
    } else {
      if (_strength(nativeType) > _strength(pending.nativeType)) {
        pending.nativeType = nativeType;
        pending.emit = emit;
      }
    }
    // Feedback must not hold navigation, reconnects, dialogs or refreshing open
    // while a platform implementation fails to reply.
    return Future<void>.value();
  }

  static int _strength(String? type) => switch (type) {
    'HapticFeedbackType.selectionClick' => 0,
    'HapticFeedbackType.lightImpact' => 1,
    'HapticFeedbackType.mediumImpact' => 2,
    'HapticFeedbackType.heavyImpact' => 3,
    _ => 4,
  };

  static void _flush() {
    final pending = _pending;
    _pending = null;
    if (pending == null) return;
    try {
      final now = _elapsed();
      final last = _lastAt;
      if (!enabled || (last != null && now - last < minGap)) return;
      _lastAt = now;
      unawaited(
        runZoned(
          () => _emit(pending),
          zoneValues: <Object, Object>{_platformEmission: true},
        ).catchError((Object _) {
          // Missing vibrator support must never break an interaction.
        }),
      );
    } catch (_) {
      // Missing vibrator support must never break an interaction.
    }
  }

  static Future<void> _emit(_PendingPulse pending) async {
    final startedAt = _elapsed();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await nativeChannel.invokeMethod<void>('pulse', <String, Object?>{
          'type': pending.nativeType,
        });
        return;
      } on MissingPluginException {
        // Keep Flutter-only hosts and tests usable without our Android Activity.
      } on PlatformException {
        // A broken native channel still has the standard Flutter fallback.
      }
    }
    // A delayed platform failure must not replay an old tap after the switch
    // was turned off or the user has already moved to another interaction.
    if (enabled && _elapsed() - startedAt <= minGap) await pending.emit();
  }

  static Future<void> selection() => routePlatformPulse(
    'HapticFeedbackType.selectionClick',
    HapticFeedback.selectionClick,
  );
  static Future<void> tap() => routePlatformPulse(
    'HapticFeedbackType.lightImpact',
    HapticFeedback.lightImpact,
  );
  static Future<void> toggle() => tap();
  static Future<void> refresh() => routePlatformPulse(
    'HapticFeedbackType.mediumImpact',
    HapticFeedback.mediumImpact,
  );
  static Future<void> success() => tap();
  static Future<void> confirm() => refresh();
  static Future<void> warning() => routePlatformPulse(
    'HapticFeedbackType.heavyImpact',
    HapticFeedback.heavyImpact,
  );

  @visibleForTesting
  static void resetForTest({Duration Function()? elapsed}) {
    _pending = null;
    _lastAt = null;
    _elapsed = elapsed ?? () => _clock.elapsed;
    enabled = true;
  }
}

class _PendingPulse {
  _PendingPulse(this.nativeType, this.emit);
  String? nativeType;
  Future<void> Function() emit;
}
