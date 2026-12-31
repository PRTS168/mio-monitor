import 'dart:math' as math;
import 'dart:ui' show GestureSettings;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

Future<void> _openList(WidgetTester tester, double slop) async {
  tester.view.gestureSettings = GestureSettings(
    physicalTouchSlop: slop * tester.view.devicePixelRatio,
  );
  addTearDown(tester.view.resetGestureSettings);
  final navigatorKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    HostApp(navigatorKey: navigatorKey, home: const HostScaffold()),
  );
  navigatorKey.currentState!.push(
    CardPageRoute<void>(
      builder: (_) => HostScaffold(
        body: ListView.builder(
          itemExtent: 50,
          itemBuilder: (_, index) => Text('row $index'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _scrolled(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

bool _dragsBack(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator)).userGestureInProgress;

void main() {
  testWidgets(
    'a swipe goes back at a slight slant and scrolls at 35 degrees',
    (tester) async {
      final (slop, slight) = switch (defaultTargetPlatform) {
        TargetPlatform.iOS => (10.0, 25),
        _ => (8.0, 20),
      };
      await _openList(tester, slop);
      for (final degrees in [slight, 35]) {
        final gesture = await tester.startGesture(const Offset(100, 500));
        final step = Offset.fromDirection(-degrees * math.pi / 180, 400 / 60);
        for (var i = 0; i < 12; i++) {
          await gesture.moveBy(step);
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(_dragsBack(tester), degrees == slight);
        expect(_scrolled(tester) > 0, degrees != slight);
        await gesture.up();
        await tester.pumpAndSettle();
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'a swipe let go before 30 across moves neither the page nor the list',
    (tester) async {
      await _openList(tester, 10);
      final rest = tester.getTopLeft(find.text('row 0'));
      final gesture = await tester.startGesture(const Offset(100, 500));
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(
          const Offset(7, 0),
          timeStamp: Duration(milliseconds: 8 * i),
        );
      }
      await gesture.moveBy(
        const Offset(0, -40),
        timeStamp: const Duration(milliseconds: 32),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(_dragsBack(tester), isFalse);

      await gesture.up(timeStamp: const Duration(milliseconds: 40));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_dragsBack(tester), isFalse);
      expect(tester.getTopLeft(find.text('row 0')), rest);
      expect(_scrolled(tester), 0);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
