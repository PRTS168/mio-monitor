import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

const _ratio = 1.25;
const _pixel = 1 / _ratio;

typedef _Edges = ({bool above, bool below});

const _Edges _none = (above: false, below: false);
const _Edges _above = (above: true, below: false);
const _Edges _below = (above: false, below: true);

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget body, {
    bool segmented = false,
  }) async {
    tester.view.devicePixelRatio = _ratio;
    tester.view.physicalSize = const Size(500, 1000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        child: SegmentedListScope(
          segmented: segmented,
          child: HostScaffold(body: body),
        ),
      ),
    );
  }

  Widget row(int index, {bool separated = true}) => DecorationListItem(
    title: Text('row $index'),
    separated: separated,
    onPressed: () {},
  );

  Widget placed(int index, ItemPosition position) =>
      ItemPositionProvider(position: position, child: row(index));

  Finder rowOf(int index) =>
      find.widgetWithText(DecorationListItem, 'row $index');

  /// The edges the row runs a device pixel past, in its card's resting color.
  _Edges edgesOf(WidgetTester tester, int index) {
    final finder = rowOf(index);
    final context = tester.element(finder);
    final color = context.raisedSurfaceLevel.colorOf(context.colorScheme);
    final size = tester.getSize(finder);
    bool runsPast(double edge) {
      final rect = Rect.fromLTRB(0, edge - _pixel, size.width, edge + _pixel);
      final pattern = paints
        ..something(
          (method, arguments) =>
              method == #drawRect &&
              (arguments[1] as Paint).color.toARGB32() == color.toARGB32() &&
              rectMoreOrLessEquals(rect).matches(arguments[0], {}),
        );
      return (pattern as Matcher).matches(
        tester.renderObject(finder),
        <dynamic, dynamic>{},
      );
    }

    return (above: runsPast(0), below: runsPast(size.height));
  }

  testWidgets('every row of a group but the last runs under the next', (
    tester,
  ) async {
    await pump(
      tester,
      generateSection(items: [row(0), row(1, separated: false), row(2)]),
    );

    expect(edgesOf(tester, 0), _below);
    expect(edgesOf(tester, 1), _below);
    expect(edgesOf(tester, 2), _none);
  });

  testWidgets('segmented rows and a row on its own stay in their bounds', (
    tester,
  ) async {
    await pump(
      tester,
      Column(
        children: [
          generateGroup([row(0), row(1)]),
          row(2),
        ],
      ),
      segmented: true,
    );
    expect(edgesOf(tester, 0), _none);
    expect(edgesOf(tester, 1), _none);

    await pump(tester, Column(children: [row(2), row(3)]));
    expect(edgesOf(tester, 2), _none);
  });

  testWidgets('a dragged row stays in its bounds', (tester) async {
    await pump(
      tester,
      Column(
        children: [
          ProxyDecoratorProvider(
            isProxyDecorator: true,
            lift: 1,
            dropping: false,
            child: placed(0, ItemPosition.middle),
          ),
          placed(1, ItemPosition.end),
        ],
      ),
    );

    expect(edgesOf(tester, 0), _none);
  });

  testWidgets('a hovered or pressed row takes no color under the next', (
    tester,
  ) async {
    await pump(tester, generateSection(items: [row(0), row(1)]));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(rowOf(0)));
    await tester.pumpAndSettle();
    expect(edgesOf(tester, 0), _below);

    await mouse.down(tester.getCenter(rowOf(0)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(edgesOf(tester, 0), _below);
    await mouse.up();
    await tester.pumpAndSettle();
  });

  testWidgets('rows of a reversed list run under the row above', (
    tester,
  ) async {
    await pump(
      tester,
      PrismListView(
        reverse: true,
        itemCount: 3,
        itemBuilder: (_, index) =>
            placed(index, ItemPosition.get(2 - index, 3)),
      ),
    );

    expect(edgesOf(tester, 2), _none);
    expect(edgesOf(tester, 1), _above);
    expect(edgesOf(tester, 0), _above);
  });

  testWidgets('a row under one in the sliver before it runs under that', (
    tester,
  ) async {
    await pump(
      tester,
      CustomScrollView(
        slivers: [
          SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(child: placed(0, ItemPosition.start)),
              SliverPrismList(
                itemCount: 2,
                itemBuilder: (_, index) =>
                    placed(index + 1, ItemPosition.middle),
              ),
              SliverToBoxAdapter(child: placed(3, ItemPosition.end)),
            ],
          ),
        ],
      ),
    );

    expect(edgesOf(tester, 0), _none);
    expect(edgesOf(tester, 1), (above: true, below: true));
    expect(edgesOf(tester, 2), _none);
    expect(edgesOf(tester, 3), _above);
  });

  testWidgets('the last row built runs under the one still to come', (
    tester,
  ) async {
    await pump(
      tester,
      PrismListView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(0),
        itemCount: 100,
        itemBuilder: (_, index) => placed(index, ItemPosition.get(index, 100)),
      ),
    );

    final last = tester.widgetList(find.byType(DecorationListItem)).length - 1;
    expect(edgesOf(tester, last), _below);
  });

  testWidgets('a settled animated entry does not cut the row off', (
    tester,
  ) async {
    Widget entries(int count) => Column(
      children: [
        AnimatedEntries(
          grouped: true,
          children: [
            for (var index = 0; index < count; index++)
              KeyedSubtree(key: ValueKey(index), child: row(index)),
          ],
        ),
      ],
    );
    List<Clip> clips() => [
      for (final clip in tester.widgetList<ClipRect>(
        find.descendant(
          of: find.byType(EntryTransition),
          matching: find.byType(ClipRect),
        ),
      ))
        clip.clipBehavior,
    ];

    await pump(tester, entries(1));
    expect(clips(), [Clip.none]);

    await pump(tester, entries(2));
    await tester.pump(const Duration(milliseconds: 50));
    expect(clips(), [Clip.none, Clip.hardEdge]);

    await tester.pumpAndSettle();
    expect(clips(), [Clip.none, Clip.none]);
    expect(edgesOf(tester, 0), _below);
  });
}
