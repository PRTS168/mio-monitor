import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/test_app.dart';

void main() {
  BorderSide ring(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(Slider),
        matching: find.byType(DecoratedBox),
      ),
    );
    return ((box.decoration as ShapeDecoration).shape as OutlinedBorder).side;
  }

  testWidgets('a slider reached from the keyboard wears a ring, one that is '
      'dragged does not', (tester) async {
    var value = 0.5;
    await tester.pumpWidget(
      TestApp(
        child: Center(
          child: StatefulBuilder(
            builder: (_, setState) => Slider(
              value: value,
              onChanged: (next) => setState(() => value = next),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(Slider), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(ring(tester), BorderSide.none);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final colors = tester.element(find.byType(Slider)).colorScheme;
    expect(ring(tester), focusRingSide(colors, standsOff: true));
    final before = value;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(value, greaterThan(before));
  });

  testWidgets('a held press that turns into a scroll leaves the value alone, '
      'and a tap sets it once', (tester) async {
    final changes = <double>[];
    final ends = <double>[];
    await tester.pumpWidget(
      TestApp(
        child: ListView(
          children: [
            Slider(value: 0.5, onChanged: changes.add, onChangeEnd: ends.add),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    final slider = tester.getRect(find.byType(Slider));
    final spot = Offset(slider.left + slider.width / 4, slider.center.dy);

    final press = await tester.startGesture(spot);
    await tester.pump(const Duration(milliseconds: 200));
    for (var step = 0; step < 5; step++) {
      await press.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await press.up();
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(ends, isEmpty);

    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    await tester.tapAt(spot);
    await tester.pumpAndSettle();
    expect(changes.single, closeTo(0.25, 0.05));
    expect(ends, changes);
  });
}
