import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('the dock cancels a press on a removed destination', (
    tester,
  ) async {
    final selected = <int>[];
    Future<void> pump(List<int> tabs) => tester.pumpWidget(
      TestApp(
        child: Center(
          child: SizedBox(
            width: 320,
            height: 62,
            child: FloatingNavigationBar(
              destinations: [
                for (final i in tabs)
                  NavigationDestination(glyph: Glyphs.close, label: 'Tab $i'),
              ],
              selectedIndex: 0,
              onSelected: selected.add,
            ),
          ),
        ),
      ),
    );

    await pump([0, 1, 2, 3]);
    await tester.pumpAndSettle();
    final press = await tester.startGesture(
      tester.getCenter(find.text('Tab 3').first),
    );
    await pump([0, 1]);
    await press.up();
    await tester.pumpAndSettle();
    expect(selected, isEmpty);
    await pump([0, 1, 2, 3]);
    await tester.pumpAndSettle();
    final middle = await tester.startGesture(
      tester.getCenter(find.text('Tab 1').first),
    );
    await pump([0, 2, 3]);
    await middle.up();
    await tester.pumpAndSettle();
    expect(selected, isEmpty);

    final retained = await tester.startGesture(
      tester.getCenter(find.text('Tab 2').first),
    );
    await pump([0, 2, 3]);
    await retained.up();
    await tester.pumpAndSettle();
    expect(selected, [1]);
  });

  testWidgets('a drag held still within a wide destination stays on it, past '
      'the midpoint to a narrow one', (tester) async {
    const labels = ['Dashboard', 'Apps', 'Requests', 'Profiles', 'Tools'];
    final selected = <int>[];
    await tester.pumpWidget(
      TestApp(
        child: Center(
          child: SizedBox(
            width: 360,
            height: 62,
            child: FloatingNavigationBar(
              destinations: [
                for (final label in labels)
                  NavigationDestination(glyph: Glyphs.close, label: label),
              ],
              selectedIndex: 4,
              onSelected: selected.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byType(FloatingNavigationBar));
    final lenses = NavigationDock.restingLensesOf(bar.width, [
      for (final label in labels) label.length * 10.0,
    ]);
    final (wide, narrow) = (lenses[0], lenses[1]);
    final edge = (wide.start + wide.width + narrow.start) / 2;
    final midpoint =
        (wide.start + wide.width / 2 + narrow.start + narrow.width / 2) / 2;
    expect(edge - midpoint, greaterThan(2));

    final drag = await tester.startGesture(
      Offset(bar.left + wide.start + wide.width / 2, bar.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 16));
    for (var step = 1; step <= 20; step++) {
      final from = wide.start + wide.width / 2;
      await drag.moveTo(
        Offset(bar.left + from + (edge - 1 - from) * step / 20, bar.center.dy),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();

    expect(selected, [0]);
  });
}
