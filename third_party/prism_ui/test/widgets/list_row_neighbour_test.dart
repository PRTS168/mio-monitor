import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

/// Rows are numbered from the top of the screen down, whichever way they stack.
void main() {
  Widget row(int number, int count, {bool invalid = false}) =>
      ItemPositionProvider(
        position: ItemPosition.get(number, count),
        child: DecorationListItem(
          title: Text('row $number'),
          invalid: invalid,
          onPressed: () {},
        ),
      );

  Finder rowOf(int number) =>
      find.widgetWithText(DecorationListItem, 'row $number');

  Future<void> pump(WidgetTester tester, Widget list) =>
      tester.pumpWidget(TestApp(child: HostScaffold(body: list)));

  Future<TestGesture> press(WidgetTester tester, int number) async {
    final gesture = await tester.startGesture(tester.getCenter(rowOf(number)));
    // A list waits to see whether the touch scrolls it.
    await tester.pump(const Duration(milliseconds: 200));
    return gesture;
  }

  bool hasLine(WidgetTester tester, int number) {
    final color = Divider.colorOf(tester.element(rowOf(number)));
    final pattern = paints
      ..something(
        (method, arguments) =>
            method == #drawRect &&
            (arguments[1] as Paint).color.toARGB32() == color.toARGB32(),
      );
    return (pattern as Matcher).matches(
      tester.renderObject(rowOf(number)),
      <dynamic, dynamic>{},
    );
  }

  List<bool> linesOf(WidgetTester tester, int count) => [
    for (var number = 0; number < count; number++) hasLine(tester, number),
  ];

  /// What the row last painted, a new layer each time it paints again.
  Layer? pictureOf(WidgetTester tester, int number) {
    RenderObject node = tester.renderObject(rowOf(number));
    while (!node.isRepaintBoundary) {
      node = node.parent!;
    }
    return node.debugLayer!.firstChild;
  }

  for (final reverse in [false, true]) {
    final kind = reverse ? 'reversed' : 'forward';

    testWidgets('pressing a row of a $kind list hides the lines on both its '
        'edges until release', (tester) async {
      await pump(
        tester,
        PrismListView(
          reverse: reverse,
          itemCount: 4,
          itemBuilder: (_, index) => row(reverse ? 3 - index : index, 4),
        ),
      );
      expect(linesOf(tester, 4), [true, true, true, false]);
      final above = pictureOf(tester, 1);

      final gesture = await press(tester, 2);
      expect(linesOf(tester, 4), [true, false, false, false]);
      expect(pictureOf(tester, 1), isNot(same(above)));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(linesOf(tester, 4), [true, true, true, false]);
    });

    testWidgets('rows of a $kind list and of the slivers beside it are '
        'neighbours', (tester) async {
      final slivers = [
        SliverToBoxAdapter(child: row(0, 4)),
        SliverPrismList(
          itemCount: 2,
          itemBuilder: (_, index) => row(reverse ? 2 - index : index + 1, 4),
        ),
        SliverToBoxAdapter(child: row(3, 4)),
      ];
      await pump(
        tester,
        CustomScrollView(
          reverse: reverse,
          slivers: [
            SliverMainAxisGroup(
              slivers: reverse ? slivers.reversed.toList() : slivers,
            ),
          ],
        ),
      );
      final above = pictureOf(tester, 2);

      final last = await press(tester, 3);
      expect(linesOf(tester, 4), [true, true, false, false]);
      expect(pictureOf(tester, 2), isNot(same(above)));
      await last.up();
      await tester.pumpAndSettle();

      final first = await press(tester, 1);
      expect(linesOf(tester, 4), [false, false, true, false]);
      await first.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a highlighted row built under one already painted in a $kind '
        'list hides the line between them', (tester) async {
      const count = 100;
      const marked = 50;
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pump(
        tester,
        CustomScrollView(
          reverse: reverse,
          controller: controller,
          scrollCacheExtent: const ScrollCacheExtent.pixels(0),
          slivers: [
            SliverFixedExtentList.builder(
              itemExtent: 60,
              itemCount: count,
              itemBuilder: (_, index) {
                final number = reverse ? count - 1 - index : index;
                return row(number, count, invalid: number == marked);
              },
            ),
          ],
        ),
      );
      final view = controller.position.viewportDimension;
      final edge = reverse ? (count - marked) * 60.0 : marked * 60.0 - view;
      final outward = reverse ? 1 : -1;

      controller.jumpTo(edge + outward * 10);
      await tester.pump();
      expect(rowOf(marked), findsNothing);
      final above = pictureOf(tester, marked - 1);

      controller.jumpTo(edge - outward * 10);
      await tester.pump();
      expect(rowOf(marked), findsOneWidget);
      expect(hasLine(tester, marked - 1), isFalse);
      expect(pictureOf(tester, marked - 1), isNot(same(above)));
    });
  }

  testWidgets('the last row built keeps its line when a highlighted row '
      'follows the list', (tester) async {
    await pump(
      tester,
      CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(0),
        slivers: [
          SliverPrismList(
            itemCount: 100,
            itemBuilder: (_, index) => row(index, 101),
          ),
          SliverToBoxAdapter(child: row(100, 101, invalid: true)),
        ],
      ),
    );

    final built = tester
        .widgetList(find.byType(DecorationListItem, skipOffstage: false))
        .length;
    expect(built, lessThan(100));
    expect(hasLine(tester, built - 2), isTrue);
  });
}
