import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Whether shortcuts take Command, as on Apple's platforms, and not Control.
bool get usesCommandKey => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => true,
  _ => false,
};

SingleActivator controlSingleActivator(
  LogicalKeyboardKey trigger, {
  bool alt = false,
  bool includeRepeats = true,
}) => SingleActivator(
  trigger,
  control: !usesCommandKey,
  meta: usesCommandKey,
  alt: alt,
  includeRepeats: includeRepeats,
);
