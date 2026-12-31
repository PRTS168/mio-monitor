import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import '../helpers/test_app.dart';

void main() {
  final navigatorKey = GlobalKey<NavigatorState>();
  // A transition's first tick reads a frame of the 200 ms fade ahead.
  const firstFrame = 1 / 60 / 0.2;

  Future<void> pumpHome(WidgetTester tester) {
    return tester.pumpWidget(
      HostApp(navigatorKey: navigatorKey, home: const SizedBox()),
    );
  }

  FadePageRoute<void> loadingRoute(
    ValueListenable<bool> loading, {
    String content = 'content',
  }) {
    return FadePageRoute<void>(
      builder: (_) => ValueListenableBuilder(
        valueListenable: loading,
        builder: (_, loading, _) => NullStatusSwitcher(
          isLoading: loading,
          loadingStatus: const Text('loading'),
          child: Text(content),
        ),
      ),
    );
  }

  testWidgets('a load that ends within the hold moves in with its content', (
    tester,
  ) async {
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    final route = loadingRoute(loading);
    unawaited(navigatorKey.currentState!.push(route));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(route.animation!.value, 0);
    expect(find.text('loading', skipOffstage: false), findsNothing);

    loading.value = false;
    await tester.pump(Duration.zero);
    expect(route.animation!.value, 0);
    expect(find.text('content'), findsOneWidget);
    expect(
      tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('content'),
              matching: find.descendant(
                of: find.byType(NullStatusSwitcher),
                matching: find.byType(FadeTransition),
              ),
            ),
          )
          .every((fade) => fade.opacity.value == 1),
      isTrue,
    );

    await tester.pump(Duration.zero);
    await tester.pump(const Duration(milliseconds: 100));
    expect(route.animation!.value, closeTo(0.5 + firstFrame, 0.01));
  });

  testWidgets('a page that moved in with its content fades what follows', (
    tester,
  ) async {
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    final empty = ValueNotifier(false);
    addTearDown(loading.dispose);
    addTearDown(empty.dispose);
    unawaited(
      navigatorKey.currentState!.push(
        FadePageRoute<void>(
          builder: (_) => ListenableBuilder(
            listenable: Listenable.merge([loading, empty]),
            builder: (_, _) => NullStatusSwitcher(
              isLoading: loading.value,
              isEmpty: empty.value,
              nullStatus: const NullStatus(
                label: 'empty',
                illustration: Illustration.search,
              ),
              child: const Text('content'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    loading.value = false;
    await tester.pumpAndSettle();

    empty.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('content'), findsOneWidget);
    expect(find.text('empty'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('content'), findsNothing);
  });

  testWidgets('a load that outlasts the hold turns a spinner and keeps its '
      'content for the end of the push', (tester) async {
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    final route = loadingRoute(loading);
    unawaited(navigatorKey.currentState!.push(route));

    await tester.pump();
    await tester.pump(arrivalHoldLimit - const Duration(milliseconds: 1));
    expect(find.text('loading', skipOffstage: false), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('loading'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 50));
    expect(route.animation!.value, greaterThan(0));

    loading.value = false;
    while (route.animation!.isAnimating) {
      expect(find.text('content'), findsNothing);
      expect(find.text('loading'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('content'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('loading'), findsNothing);
  });

  testWidgets('a load that ends after the push shows its content at once', (
    tester,
  ) async {
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    unawaited(navigatorKey.currentState!.push(loadingRoute(loading)));
    await tester.pump();
    await tester.pump(arrivalHoldLimit);
    await tester.pumpAndSettle();
    expect(find.text('loading'), findsOneWidget);

    loading.value = false;
    await tester.pump();
    expect(find.text('content'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('loading'), findsNothing);
  });

  testWidgets('a load that ends under reduced motion shows its content at '
      'once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    final route = CardPageRoute<void>(
      builder: (_) => ValueListenableBuilder(
        valueListenable: loading,
        builder: (_, loading, _) => NullStatusSwitcher(
          isLoading: loading,
          loadingStatus: const Text('loading'),
          child: const Text('content'),
        ),
      ),
    );
    unawaited(navigatorKey.currentState!.push(route));
    await tester.pump();
    await tester.pump(arrivalHoldLimit);
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('loading'), findsOneWidget);

    loading.value = false;
    await tester.pump();
    expect(find.text('content'), findsOneWidget);
    expect(find.text('loading'), findsNothing);
    await tester.pumpAndSettle();
  });

  group('a side sheet, whose push is never held,', () {
    Future<ModalSideSheetRoute<void>> open(
      WidgetTester tester,
      ValueListenable<bool> loading,
    ) async {
      await pumpHome(tester);
      final route = ModalSideSheetRoute<void>(
        builder: (_) => ValueListenableBuilder(
          valueListenable: loading,
          builder: (_, loading, _) => NullStatusSwitcher(
            isLoading: loading,
            loadingStatus: const Text('loading'),
            child: const Text('content'),
          ),
        ),
      );
      unawaited(navigatorKey.currentState!.push(route));
      await tester.pump();
      return route;
    }

    testWidgets('takes a quick load on the way', (tester) async {
      final loading = ValueNotifier(true);
      addTearDown(loading.dispose);
      final route = await open(tester, loading);
      await tester.pump(const Duration(milliseconds: 50));

      loading.value = false;
      await tester.pump();
      expect(route.animation!.isAnimating, isTrue);
      expect(find.text('content'), findsOneWidget);
      expect(find.text('loading'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('closing early takes no content', (tester) async {
      final loading = ValueNotifier(true);
      addTearDown(loading.dispose);
      await open(tester, loading);
      await tester.pump(const Duration(milliseconds: 50));

      navigatorKey.currentState!.pop();
      loading.value = false;
      await tester.pump();
      expect(find.byType(NullStatusSwitcher), findsOneWidget);
      expect(find.text('content'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('takes a longer load once it has settled', (tester) async {
      final loading = ValueNotifier(true);
      addTearDown(loading.dispose);
      final route = await open(tester, loading);
      await tester.pump(arrivalHoldLimit);
      expect(find.text('loading'), findsOneWidget);

      loading.value = false;
      await tester.pump(const Duration(milliseconds: 50));
      expect(route.animation!.isAnimating, isTrue);
      expect(find.text('content'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('content'), findsOneWidget);
      expect(find.text('loading'), findsNothing);
    });
  });

  testWidgets('a page tapped for again while its push is held opens once', (
    tester,
  ) async {
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    var pushes = 0;
    await tester.pumpWidget(
      HostApp(
        navigatorKey: navigatorKey,
        home: Center(
          child: GestureDetector(
            onTap: () {
              pushes++;
              unawaited(navigatorKey.currentState!.push(loadingRoute(loading)));
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    final target = tester.getCenter(find.text('open'));

    await tester.tapAt(target);
    await tester.pump();
    for (var tap = 0; tap < 3; tap++) {
      await tester.tapAt(target);
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(pushes, 1);

    loading.value = false;
    await tester.pumpAndSettle();
    expect(find.text('content'), findsOneWidget);
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(navigatorKey.currentState!.canPop(), isFalse);
  });

  testWidgets('fast ready data skips loading without waiting', (tester) async {
    await pumpHome(tester);
    final route = FadePageRoute<void>(
      builder: (_) =>
          const NullStatusSwitcher(isLoading: false, child: Text('ready')),
    );
    unawaited(navigatorKey.currentState!.push(route));

    await tester.pump();
    expect(find.text('ready', skipOffstage: false), findsOneWidget);
    expect(find.byType(ActivityIndicator, skipOffstage: false), findsNothing);
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpAndSettle();
    expect(find.text('ready'), findsOneWidget);
  });

  testWidgets('popping mid-loading cancels the timer and never reveals', (
    tester,
  ) async {
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    final route = FadePageRoute<void>(
      builder: (_) => ValueListenableBuilder(
        valueListenable: loading,
        builder: (_, loading, _) => NullStatusSwitcher(
          isLoading: loading,
          loadingStatus: const Text('loading'),
          child: const Text('content'),
        ),
      ),
    );
    unawaited(navigatorKey.currentState!.push(route));

    await tester.pump();
    await tester.pump(arrivalHoldLimit);
    await tester.pump(const Duration(milliseconds: 50));
    navigatorKey.currentState!.pop();
    loading.value = false;
    await tester.pump();
    expect(find.text('content'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('loading'), findsNothing);
    expect(find.text('content'), findsNothing);
  });

  testWidgets('disposing mid-loading leaves no pending timer', (tester) async {
    await pumpHome(tester);
    unawaited(
      navigatorKey.currentState!.push(
        FadePageRoute<void>(
          builder: (_) => const NullStatusSwitcher(
            isLoading: true,
            loadingStatus: Text('loading'),
            child: Text('content'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpWidget(const HostApp(home: SizedBox()));
    await tester.pump();
    expect(find.text('loading'), findsNothing);
  });

  testWidgets('a covered page shows its content as soon as it is loaded', (
    tester,
  ) async {
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    unawaited(
      navigatorKey.currentState!.push(loadingRoute(loading, content: 'below')),
    );
    await tester.pump();
    await tester.pump(arrivalHoldLimit);
    await tester.pumpAndSettle();
    unawaited(
      navigatorKey.currentState!.push(
        FadePageRoute<void>(builder: (_) => const Text('above')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('below', skipOffstage: false), findsNothing);

    loading.value = false;
    await tester.pump();
    expect(find.text('below', skipOffstage: false), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('a home page shows its content as soon as it is loaded', (
    tester,
  ) async {
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    await tester.pumpWidget(
      HostApp(
        navigatorKey: navigatorKey,
        home: ValueListenableBuilder(
          valueListenable: loading,
          builder: (_, loading, _) => NullStatusSwitcher(
            isLoading: loading,
            child: const Text('content'),
          ),
        ),
      ),
    );
    expect(find.byType(ActivityIndicator), findsOneWidget);

    loading.value = false;
    await tester.pump();
    expect(find.text('content'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(ActivityIndicator), findsNothing);
  });

  testWidgets('a status dropped once loaded still leaves as it came', (
    tester,
  ) async {
    await pumpHome(tester);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    final route = FadePageRoute<void>(
      builder: (_) => ValueListenableBuilder(
        valueListenable: loading,
        builder: (_, loading, _) => NullStatusSwitcher(
          isLoading: loading,
          loadingStatus: loading ? const Text('loading') : null,
          child: const Text('content'),
        ),
      ),
    );
    unawaited(navigatorKey.currentState!.push(route));
    await tester.pump();
    await tester.pump(arrivalHoldLimit);
    await tester.pumpAndSettle();
    loading.value = false;
    await tester.pump();
    expect(find.text('loading'), findsOneWidget);
    expect(find.byType(ActivityIndicator), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('content'), findsOneWidget);
    expect(find.text('loading'), findsNothing);
  });
}
