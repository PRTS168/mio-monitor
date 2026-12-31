import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/scrollbar.dart';
import '../helpers/test_app.dart';

const _mobile = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.windows,
});

Widget _app({required bool isMobile, required Widget home}) => HostApp(
  builder: (_, child) => ViewScope(
    size: isMobile ? const Size(400, 800) : const Size(1400, 1000),
    isMobile: isMobile,
    child: child!,
  ),
  home: home,
);

Widget _rows(ScrollController controller, {ScrollPhysics? physics}) =>
    ListView.builder(
      controller: controller,
      physics: physics,
      itemExtent: 60,
      itemCount: 40,
      itemBuilder: (_, index) => Text('row $index'),
    );

class _Feed extends StatefulWidget {
  const _Feed({required this.controller, this.count = 60});

  final ScrollController controller;
  final int count;

  @override
  State<_Feed> createState() => _FeedState();
}

class _FeedState extends State<_Feed> {
  var _following = true;

  @override
  Widget build(BuildContext context) => ScrollToEndBox(
    controller: widget.controller,
    enable: _following,
    onCancelToEnd: () => setState(() => _following = false),
    onResumeToEnd: () => setState(() => _following = true),
    child: PrismListView(
      reverse: true,
      controller: widget.controller,
      physics: FollowEndScrollPhysics.of(
        context,
        isFollowing: () => _following,
      ),
      anchorAtEnd: true,
      estimatedItemExtent: 72,
      itemCount: widget.count,
      itemBuilder: (_, index) => SizedBox(
        key: ValueKey(index),
        height: 40.0 + index % 3 * 7,
        child: Text('record $index'),
      ),
    ),
  );
}

void main() {
  late ScrollController controller;

  setUp(() => controller = ScrollController());
  tearDown(() => controller.dispose());

  double pastEnd() => controller.offset - controller.position.maxScrollExtent;

  Future<void> toEnd(WidgetTester tester) async {
    double? end;
    while (end != controller.position.maxScrollExtent) {
      end = controller.position.maxScrollExtent;
      controller.jumpTo(end);
      await tester.pump();
    }
  }

  Future<TestGesture> pull(WidgetTester tester, Finder list, double dy) async {
    final finger = await tester.startGesture(tester.getCenter(list));
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(Offset(0, dy / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    return finger;
  }

  Future<void> expectBounces(
    WidgetTester tester,
    Finder list, {
    double dy = -200,
  }) async {
    await toEnd(tester);
    final finger = await pull(tester, list, dy);
    expect(pastEnd(), greaterThan(20));
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    expect(pastEnd(), moreOrLessEquals(0));
  }

  group('the mobile view bounces', () {
    testWidgets('a page', (tester) async {
      await tester.pumpWidget(_app(isMobile: true, home: _rows(controller)));
      await expectBounces(tester, find.byType(ListView));
    }, variant: _mobile);

    testWidgets('a page with a scroll behavior of its own', (tester) async {
      for (final behavior in <ScrollBehavior>[
        const ShowBarScrollBehavior(),
        const HiddenBarScrollBehavior(),
        const BaseScrollBehavior().copyWith(scrollbars: false),
      ]) {
        await tester.pumpWidget(
          _app(
            isMobile: true,
            home: ScrollConfiguration(
              behavior: behavior,
              child: _rows(controller),
            ),
          ),
        );
        await expectBounces(tester, find.byType(ListView));
      }
    }, variant: _mobile);

    testWidgets('a record list', (tester) async {
      await tester.pumpWidget(
        _app(isMobile: true, home: _Feed(controller: controller)),
      );
      await expectBounces(tester, find.byType(PrismListView), dy: 200);
    }, variant: _mobile);

    testWidgets('a list in a bottom sheet', (tester) async {
      late BuildContext opener;
      await tester.pumpWidget(
        _app(
          isMobile: true,
          home: Builder(
            builder: (context) {
              opener = context;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      unawaited(
        showSheet<void>(
          context: opener,
          builder: (context) => Builder(
            builder: (context) {
              controller.dispose();
              controller = sheetScrollController(context);
              return _rows(controller);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectBounces(tester, find.byType(ListView), dy: -500);
    }, variant: _mobile);
  });

  testWidgets('the desktop view keeps the feel of each system', (tester) async {
    await tester.pumpWidget(_app(isMobile: false, home: _rows(controller)));
    await toEnd(tester);
    var finger = await pull(tester, find.byType(ListView), -200);
    final bounces =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    expect(pastEnd(), bounces ? greaterThan(20) : 0);
    expect(
      find.byType(StretchingOverscrollIndicator),
      defaultTargetPlatform == TargetPlatform.android
          ? findsOneWidget
          : findsNothing,
    );
    await finger.up();
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      _app(isMobile: false, home: _Feed(controller: controller)),
    );
    await toEnd(tester);
    finger = await pull(tester, find.byType(PrismListView), 200);
    expect(pastEnd(), 0);
    await finger.up();
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.all(excluding: {TargetPlatform.fuchsia}));

  testWidgets('the mobile view leaves menus and sideways lists alone', (
    tester,
  ) async {
    for (final (axis, physics) in [
      (Axis.vertical, const ClampingScrollPhysics()),
      (Axis.horizontal, null),
    ]) {
      await tester.pumpWidget(
        _app(
          isMobile: true,
          home: ListView(
            key: ValueKey(axis),
            controller: controller,
            scrollDirection: axis,
            physics: physics,
            children: const [SizedBox.square(dimension: 3000)],
          ),
        ),
      );
      await toEnd(tester);
      final finger = await tester.startGesture(const Offset(400, 300));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(
          axis == Axis.vertical ? const Offset(0, -20) : const Offset(-20, 0),
        );
        await tester.pump();
      }
      expect(pastEnd(), 0);
      expect(find.byType(StretchingOverscrollIndicator), findsOneWidget);
      await finger.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('records that arrive during a pull past the end keep it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(isMobile: true, home: _Feed(controller: controller)),
    );
    await toEnd(tester);
    final finger = await pull(tester, find.byType(PrismListView), 200);
    final pulled = pastEnd();
    expect(pulled, greaterThan(20));

    for (final count in [61, 63, 93]) {
      await tester.pumpWidget(
        _app(
          isMobile: true,
          home: _Feed(controller: controller, count: count),
        ),
      );
      expect(pastEnd(), moreOrLessEquals(pulled));
    }

    await finger.up();
    await tester.pumpAndSettle();
    expect(pastEnd(), moreOrLessEquals(0));
    expect(find.text('record 92'), findsOneWidget);
  });

  testWidgets('easing a pull back past the end goes on following', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(isMobile: true, home: _Feed(controller: controller)),
    );
    await toEnd(tester);
    final finger = await pull(tester, find.byType(PrismListView), 200);
    await finger.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(pastEnd(), greaterThan(0));

    await tester.pumpWidget(
      _app(isMobile: true, home: _Feed(controller: controller, count: 90)),
    );
    await finger.up();
    await tester.pumpAndSettle();
    expect(pastEnd(), moreOrLessEquals(0));
    expect(find.text('record 89'), findsOneWidget);
  });

  testWidgets('a thumb dragged past its track stops the list at its end', (
    tester,
  ) async {
    for (final reverse in [false, true]) {
      await tester.pumpWidget(
        _app(
          isMobile: true,
          home: Scrollbar(
            controller: controller,
            child: ListView.builder(
              controller: controller,
              reverse: reverse,
              itemExtent: 60,
              itemCount: 400,
              itemBuilder: (_, index) => Text('row $index'),
            ),
          ),
        ),
      );
      controller.jumpTo(9000);
      await tester.pump();
      final finger = await tester.startGesture(
        await revealScrollbarThumb(tester),
      );
      for (final (dy, atEnd) in [(700.0, !reverse), (-1400.0, reverse)]) {
        await finger.moveBy(Offset(0, dy));
        await tester.pump();
        final position = controller.position;
        expect(
          position.pixels,
          moreOrLessEquals(atEnd ? position.maxScrollExtent : 0),
        );
      }
      await finger.up();
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }
  });

  testWidgets('a jump to a row near an end does not leave the list', (
    tester,
  ) async {
    final rows = ListController();
    addTearDown(rows.dispose);
    await tester.pumpWidget(
      _app(
        isMobile: true,
        home: PrismListView(
          controller: controller,
          listController: rows,
          estimatedItemExtent: 60,
          itemCount: 40,
          itemBuilder: (_, index) =>
              SizedBox(height: 60, child: Text('row $index')),
        ),
      ),
    );
    for (final index in [39, 1]) {
      rows.jumpToItem(
        index: index,
        scrollController: controller,
        alignment: 0.5,
      );
      expect(controller.position.outOfRange, isFalse);
      await tester.pumpAndSettle();
    }
    expect(controller.offset, 0);
  });

  testWidgets('a list keeps its offset and rows as the view changes', (
    tester,
  ) async {
    Widget page({required bool isMobile}) =>
        _app(isMobile: isMobile, home: _rows(controller));
    await tester.pumpWidget(page(isMobile: true));
    controller.jumpTo(900);
    await tester.pump();
    final row = tester.element(find.text('row 20'));

    for (final isMobile in [false, true]) {
      await tester.pumpWidget(page(isMobile: isMobile));
      expect(controller.offset, 900);
      expect(tester.element(find.text('row 20')), same(row));
    }
  });
}
