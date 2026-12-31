import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

class _Row extends StatelessWidget {
  const _Row(this.index);

  final int index;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: MediaQuery.sizeOf(context).width,
    height: 10,
    child: Text('row $index'),
  );
}

void main() {
  late int rebuilds;

  Future<void> pushPage(WidgetTester tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      HostApp(
        navigatorKey: navigatorKey,
        home: const HostScaffold(body: Text('home')),
      ),
    );
    navigatorKey.currentState!.push(
      FadePageRoute<void>(
        builder: (_) => HostScaffold(
          body: Column(children: [for (var i = 0; i < 20; i++) _Row(i)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    rebuilds = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is _Row) {
        rebuilds++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
  }

  final page = find.text('row 0');

  double opacity(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find.ancestor(of: page, matching: find.byType(FadeTransition)).first,
      )
      .opacity
      .value;

  Future<TestGesture> drag(WidgetTester tester, double dx) async {
    final gesture = await tester.startGesture(const Offset(400, 300));
    await gesture.moveBy(const Offset(31, 0));
    await gesture.moveBy(Offset(dx, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return gesture;
  }

  testWidgets('a faded page dragged back follows the finger opaque and leaves '
      'its content as built', (tester) async {
    await pushPage(tester);
    final gesture = await drag(tester, 200);
    expect(tester.getTopLeft(page).dx, moreOrLessEquals(200, epsilon: 0.5));
    expect(opacity(tester), 1);

    await gesture.moveBy(const Offset(400, 0));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(opacity(tester), 1);
    expect(rebuilds, 0);

    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a faded page let go or lost mid-drag springs back with its '
      'content as built', (tester) async {
    await pushPage(tester);
    for (final end in [
      (TestGesture gesture) => gesture.up(),
      (TestGesture gesture) => gesture.cancel(),
    ]) {
      final gesture = await drag(tester, 100);
      expect(tester.getTopLeft(page).dx, greaterThan(50));
      await end(gesture);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(page).dx, 0);
      expect(opacity(tester), 1);
    }
    expect(rebuilds, 0);
  });

  testWidgets('a faded page popped without a drag fades where it is', (
    tester,
  ) async {
    await pushPage(tester);
    Navigator.of(tester.element(page)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(tester), inExclusiveRange(0, 1));
    expect(tester.getTopLeft(page).dx, 0);
    await tester.pumpAndSettle();
    expect(page, findsNothing);
  });
}
