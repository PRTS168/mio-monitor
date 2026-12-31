import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/test_app.dart';

const _rows = ['one', 'two', 'three'];

void main() {
  late ValueNotifier<bool> segmented;

  Future<void> pumpGroup(
    WidgetTester tester, {
    required bool initially,
    bool remoteFocus = false,
  }) async {
    segmented = ValueNotifier(initially);
    addTearDown(segmented.dispose);
    await tester.pumpWidget(
      HostApp(
        remoteFocus: remoteFocus,
        home: Center(
          child: SizedBox(
            width: 300,
            child: ValueListenableBuilder(
              valueListenable: segmented,
              builder: (context, value, _) => SegmentedListScope(
                segmented: value,
                child: generateGroup([
                  for (final row in _rows)
                    DecorationListItem(title: Text(row), onPressed: () {}),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder item(String row) => find.widgetWithText(DecorationListItem, row);

  Finder surface(String row) =>
      find.descendant(of: item(row), matching: find.byType(CardSurface));

  (double, double) corners(WidgetTester tester, String row) {
    late Object painted;
    expect(
      tester.renderObject(surface(row)),
      paints..something((method, arguments) {
        if (method != #drawRSuperellipse && method != #drawRect) {
          return false;
        }
        painted = arguments.first as Object;
        return true;
      }),
    );
    return switch (painted) {
      RSuperellipse(:final tlRadiusY, :final blRadiusY) => (
        tlRadiusY,
        blRadiusY,
      ),
      _ => (0, 0),
    };
  }

  Future<void> switchStyle(WidgetTester tester) async {
    segmented.value = !segmented.value;
    await tester.pumpAndSettle();
  }

  Future<TestGesture> hover(WidgetTester tester, String row) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text(row)));
    await tester.pumpAndSettle();
    return mouse;
  }

  testWidgets('each style shapes and spaces the rows of a run', (tester) async {
    await pumpGroup(tester, initially: false);
    double between() =>
        tester.getRect(surface('two')).top -
        tester.getRect(surface('one')).bottom;
    final height = tester.getSize(surface('two')).height;

    expect(corners(tester, 'one'), (26, 0));
    expect(corners(tester, 'two'), (0, 0));
    expect(between(), 0);

    await switchStyle(tester);
    expect(corners(tester, 'one'), (26, 6.5));
    expect(corners(tester, 'two'), (6.5, 6.5));
    expect(corners(tester, 'three'), (6.5, 26));
    expect(between(), 2);
    expect(tester.getSize(surface('two')).height, height);
    expect(tester.getSize(item('two')).height, height + 2);
    expect(tester.getSize(item('three')).height, height);

    await switchStyle(tester);
    expect(corners(tester, 'two'), (0, 0));
    expect(between(), 0);
  });

  testWidgets('a pointer resting on a row as the style changes shapes it as '
      'the new style does', (tester) async {
    await pumpGroup(tester, initially: false);
    final mouse = await hover(tester, 'two');
    expect(corners(tester, 'two'), (0, 0));

    await switchStyle(tester);
    expect(corners(tester, 'two'), (19.5, 19.5));

    await switchStyle(tester);
    expect(corners(tester, 'two'), (0, 0));

    await mouse.moveTo(Offset.zero);
    await switchStyle(tester);
    expect(corners(tester, 'two'), (6.5, 6.5));
  });

  testWidgets('a held row let go under the pointer goes back to its hovered '
      'shape without passing its resting one', (tester) async {
    await pumpGroup(tester, initially: true);
    final mouse = await hover(tester, 'two');
    await mouse.down(tester.getCenter(find.text('two')));
    await tester.pumpAndSettle();
    expect(corners(tester, 'two'), (26, 26));

    await mouse.up();
    await tester.pump();
    expect(corners(tester, 'two').$1, greaterThanOrEqualTo(19.5));

    await tester.pumpAndSettle();
    expect(corners(tester, 'two'), (19.5, 19.5));
  });

  testWidgets('a row keeps its focus as the style changes', (tester) async {
    await pumpGroup(tester, initially: false, remoteFocus: true);
    Focus.of(tester.element(find.text('two'))).requestFocus();
    await tester.pumpAndSettle();
    final focused = FocusManager.instance.primaryFocus;

    await switchStyle(tester);
    expect(FocusManager.instance.primaryFocus, same(focused));
    expect(corners(tester, 'two'), (26, 26));

    await switchStyle(tester);
    expect(FocusManager.instance.primaryFocus, same(focused));
    expect(corners(tester, 'two'), (0, 0));
  });

  testWidgets('focus reaching a row divided again leaves its corners', (
    tester,
  ) async {
    await pumpGroup(tester, initially: true, remoteFocus: true);
    await switchStyle(tester);
    final row = Focus.of(tester.element(find.text('three')));
    expect(row.hasPrimaryFocus, isFalse);

    row.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(corners(tester, 'three'), (0, 26));
    await tester.pumpAndSettle();
    expect(corners(tester, 'three'), (0, 26));
  });
}
