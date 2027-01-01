import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'mio_haptics.dart';

/// Installs the haptic messenger before native bootstrap or UI interaction.
/// Existing embedding/test bindings retain ownership of their platform channels.
class MioHapticWidgetsBinding extends WidgetsFlutterBinding {
  static WidgetsBinding ensureInitialized() {
    try {
      return WidgetsBinding.instance;
    } catch (_) {
      return MioHapticWidgetsBinding();
    }
  }

  @override
  BinaryMessenger createBinaryMessenger() =>
      MioHapticBinaryMessenger(super.createBinaryMessenger());
}

/// Decorates outgoing haptic messages without replacing any channel handlers.
class MioHapticBinaryMessenger extends BinaryMessenger {
  const MioHapticBinaryMessenger(this.delegate);

  final BinaryMessenger delegate;
  static const JSONMethodCodec _codec = JSONMethodCodec();
  static const String _platform = 'flutter/platform';

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (channel != _platform || message == null) {
      return delegate.send(channel, message);
    }
    MethodCall call;
    try {
      call = _codec.decodeMethodCall(message);
    } catch (_) {
      return delegate.send(channel, message);
    }
    if (call.method == 'HapticFeedback.vibrate') {
      if (MioHaptics.isEmittingPlatformPulse) {
        return delegate.send(channel, message);
      }
      return _haptic(
        message,
        call.arguments is String ? call.arguments as String : null,
      );
    }
    if (call.method == 'SystemSound.play' &&
        call.arguments == 'SystemSoundType.click') {
      // Android Feedback.forTap emits this sound. Keep it intact and add an
      // independently controlled selection tick without changing sound prefs.
      final response = delegate.send(channel, message);
      unawaited(
        MioHaptics.routePlatformPulse(
          'HapticFeedbackType.selectionClick',
          () async {
            await delegate.send(
              _platform,
              _codec.encodeMethodCall(
                const MethodCall(
                  'HapticFeedback.vibrate',
                  'HapticFeedbackType.selectionClick',
                ),
              ),
            );
          },
        ),
      );
      return response;
    }
    return delegate.send(channel, message);
  }

  Future<ByteData?> _haptic(ByteData message, String? type) async {
    await MioHaptics.routePlatformPulse(type, () async {
      await delegate.send(_platform, message);
    });
    // HapticFeedback returns void, including when vibration is disabled.
    return _codec.encodeSuccessEnvelope(null);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      delegate.setMessageHandler(channel, handler);

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
  ) =>
      // ignore: deprecated_member_use
      delegate.handlePlatformMessage(channel, data, callback);
}
