import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/shell/mio_shell.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_haptics.dart';
import 'package:mio_ui/ui/mio_widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'support/fake_bridge.dart';

Future<void> settleUi(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 180));
  }
}

Future<MioStore> openApp(WidgetTester tester, FakeBridge bridge) async {
  final store = MioStore(bridge: bridge);
  addTearDown(store.dispose);
  await store.init();
  await tester.pumpWidget(MioApp(store: store));
  await settleUi(tester);
  return store;
}

void main() {
  for (final mode in ['light', 'dark']) {
    testWidgets('narrow phone with large text keeps all $mode tabs usable', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bridge = FakeBridge();
      bridge.handler = (method, args) {
        final result = bridge.defaultResult(method, args);
        if (method == 'getBootstrap') {
          return <String, dynamic>{
            ...result as Map<String, dynamic>,
            'prefs': {
              'onboardDone': true,
              'themeMode': mode,
              'customTextScale': true,
              'textScale': 1.5,
              'artworkSize': 'large',
            },
          };
        }
        return result;
      };
      await openApp(tester, bridge);
      final glassCard = find.byType(MioGlassCard).first;
      final panes = find.descendant(
        of: glassCard,
        matching: find.byType(LiquidGlass),
      );
      expect(panes, findsOneWidget);
      expect(tester.widget<LiquidGlass>(panes).style.tint.a, lessThan(0.4));
      final card = tester.widget<Card>(
        find.descendant(of: glassCard, matching: find.byType(Card)).first,
      );
      expect(card.fill?.a, 0);
      expect(find.text('实时'), findsNothing);
      expect(tester.takeException(), isNull);
      final controller = tester
          .widget<MioShell>(find.byType(MioShell))
          .controller;
      for (final index in [1, 4, 3, 2, 0]) {
        controller.goTo(index);
        await settleUi(tester);
        expect(tester.takeException(), isNull, reason: '$mode tab $index');
      }
      await tester.tap(find.byTooltip('设置').last);
      await settleUi(tester);
      expect(find.text('主题与外观'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dashboard pull gesture waits for a complete refresh', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bridge = FakeBridge();
    final store = await openApp(tester, bridge);
    final sample = Completer<dynamic>();
    bridge.handler = (method, args) => method == 'forceRefresh'
        ? sample.future
        : bridge.defaultResult(method, args);
    expect(find.byType(RefreshScrollView), findsOneWidget);
    await tester.timedDragFrom(
      const Offset(200, 280),
      const Offset(0, 420),
      const Duration(milliseconds: 650),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      bridge.calls.where((call) => call.method == 'forceRefresh'),
      hasLength(1),
    );
    expect(store.refreshing, isTrue);
    sample.complete({'ts': 2, 'battery': <String, dynamic>{}});
    await settleUi(tester);
    expect(store.refreshing, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('startup failure keeps an actionable retry', (tester) async {
    final bridge = FakeBridge();
    bridge.handler = (method, args) {
      if (method == 'getBootstrap') throw StateError('unavailable');
      return bridge.defaultResult(method, args);
    };
    await openApp(tester, bridge);
    expect(find.text('无法读取设备数据'), findsOneWidget);
    expect(find.text('重试连接'), findsOneWidget);
    bridge.handler = null;
    await tester.tap(find.text('重试连接'));
    await settleUi(tester);
    expect(find.byType(MioShell), findsOneWidget);
    expect(find.text('无法读取设备数据'), findsNothing);
    expect(
      bridge.calls.where((call) => call.method == 'getBootstrap'),
      hasLength(2),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('connection retry does not wait for platform haptic completion', (
    tester,
  ) async {
    final bridge = FakeBridge();
    bridge.handler = (method, args) {
      if (method == 'getBootstrap') throw StateError('unavailable');
      return bridge.defaultResult(method, args);
    };
    await openApp(tester, bridge);
    bridge.handler = null;
    MioHaptics.resetForTest();
    addTearDown(MioHaptics.resetForTest);
    final feedback = Completer<void>();
    var feedbackRequested = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(MioHaptics.nativeChannel, (call) async {
      if (call.method == 'pulse') {
        feedbackRequested = true;
        await feedback.future;
      }
      return null;
    });
    addTearDown(() {
      if (!feedback.isCompleted) feedback.complete();
      messenger.setMockMethodCallHandler(MioHaptics.nativeChannel, null);
    });
    await tester.tap(find.text('重试连接'));
    await settleUi(tester);
    expect(feedbackRequested, isTrue);
    expect(feedback.isCompleted, isFalse);
    expect(find.byType(MioShell), findsOneWidget);
    feedback.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('repeated retry taps share one pending connection attempt', (
    tester,
  ) async {
    final bridge = FakeBridge();
    bridge.handler = (method, args) {
      if (method == 'getBootstrap') throw StateError('unavailable');
      return bridge.defaultResult(method, args);
    };
    await openApp(tester, bridge);
    bridge.handler = null;
    final disposing = Completer<void>();
    bridge.disposal = disposing.future;
    await tester.tap(find.text('重试连接'));
    await tester.tap(find.text('重试连接'));
    await tester.pump();
    expect(bridge.disposals, 1);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    disposing.complete();
    await settleUi(tester);
    expect(find.byType(MioShell), findsOneWidget);
    expect(
      bridge.calls.where((call) => call.method == 'getBootstrap'),
      hasLength(2),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('lost connection remains visible above existing readings', (
    tester,
  ) async {
    final bridge = FakeBridge();
    await openApp(tester, bridge);
    bridge.emit('bridge', {'connected': false, 'message': '连接中断，显示上次数据'});
    await settleUi(tester);
    expect(find.text('连接中断，显示上次数据'), findsOneWidget);
    expect(find.text('重试连接'), findsOneWidget);
    expect(find.byType(MioShell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
