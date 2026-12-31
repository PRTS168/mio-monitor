import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

void main() {
  BorderRadius corners(double top, double foot) => BorderRadius.vertical(
    top: Radius.circular(top),
    bottom: Radius.circular(foot),
  );

  testWidgets('a sheet on iOS rounds to 38 without display corners, square at '
      'a docked foot', (tester) async {
    expect(floatingSheetRadius(null, 0), corners(38, 0));
    expect(floatingSheetRadius(BorderRadius.zero, 1), corners(38, 38));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('any other platform without display corners takes 28', (
    tester,
  ) async {
    expect(floatingSheetRadius(null, 0), corners(28, 0));
    expect(floatingSheetRadius(null, 1), corners(28, 28));
  }, variant: TargetPlatformVariant.all(excluding: {TargetPlatform.iOS}));

  testWidgets('reported display corners keep a sheet within them on Android', (
    tester,
  ) async {
    final tight = BorderRadius.circular(24);
    expect(floatingSheetRadius(tight, 0), corners(24, 24));
    expect(floatingSheetRadius(tight, 1), corners(24, 38));
    expect(floatingSheetRadius(BorderRadius.circular(47), 0), corners(38, 38));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
