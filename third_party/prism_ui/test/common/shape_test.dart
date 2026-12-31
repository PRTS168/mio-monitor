import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

const _desktops = {
  TargetPlatform.windows,
  TargetPlatform.linux,
  TargetPlatform.macOS,
};

void main() {
  void Function(Canvas canvas) fillOf(ShapeBorder shape) =>
      (canvas) => shape.paintInterior(
        canvas,
        const Rect.fromLTWH(0, 0, 400, 53),
        Paint(),
      );

  for (final platform in TargetPlatform.values) {
    final desktop = _desktops.contains(platform);

    test('unequal corners fill as a ${desktop ? 'path' : 'superellipse'} on '
        '${platform.name}, equal ones as a superellipse', () {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final equal = AppShape.of(AppRadius.all(AppCorner.listGroup));
      final top = AppShape.top(AppCorner.listGroup);

      expect(fillOf(equal), paints..rsuperellipse());
      expect(
        fillOf(top),
        desktop
            ? (paints..path(
                includes: const [Offset(200, 26), Offset(1, 52)],
                excludes: const [Offset(1, 1), Offset(399, 1)],
              ))
            : (paints..rsuperellipse()),
      );
      for (final shape in [
        top.copyWith(side: const BorderSide()),
        ShapeBorder.lerp(equal, top, 0.5)!,
      ]) {
        expect(
          fillOf(shape),
          desktop ? (paints..path()) : (paints..rsuperellipse()),
        );
      }
    });
  }
}
