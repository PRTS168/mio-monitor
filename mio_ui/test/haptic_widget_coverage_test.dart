import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/pages/onboarding_sheet.dart';
import 'package:mio_ui/pages/theme/theme_live_preview.dart';
import 'package:mio_ui/pages/theme/theme_preview.dart';
import 'package:mio_ui/shell/mio_shell.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_haptics.dart';
import 'package:mio_ui/ui/mio_overlays.dart';
import 'package:prism_ui/prism_ui.dart';

import 'support/fake_bridge.dart';

Future<void> _settleHaptics(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 180));
  }
}

Future<MioStore> _openHapticApp(
  WidgetTester tester,
  FakeBridge bridge, {
  bool onboardDone = true,
}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  bridge.handler = (method, args) {
    final result = bridge.defaultResult(method, args);
    if (method != 'getBootstrap') return result;
    return <String, dynamic>{
      ...result as Map<String, dynamic>,
      'prefs': {
        'onboardDone': onboardDone,
        'showArtwork': false,
        'floatingBar': true,
      },
    };
  };
  final store = MioStore(bridge: bridge);
  addTearDown(store.dispose);
  await store.init();
  await tester.pumpWidget(MioApp(store: store));
  await _settleHaptics(tester);
  return store;
}

void main() {
  const nativeHaptics = MethodChannel('com.a41probe.monitor/haptics');
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final pulses = <MethodCall>[];
  var elapsed = Duration.zero;

  setUp(() {
    elapsed = Duration.zero;
    MioHaptics.resetForTest(elapsed: () => elapsed);
    pulses.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(nativeHaptics, (
      call,
    ) async {
      if (call.method == 'pulse') pulses.add(call);
      return null;
    });
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      nativeHaptics,
      null,
    );
    MioHaptics.resetForTest();
  });

  testWidgets('floating dock taps and returning home each give one tick', (
    tester,
  ) async {
    await _openHapticApp(tester, FakeBridge());
    final shell = tester.widget<MioShell>(find.byType(MioShell));
    final cpu = find.descendant(
      of: find.byType(NavigationDock),
      matching: find.text('CPU'),
    );
    expect(pulses, isEmpty);

    await tester.tapAt(tester.getCenter(cpu.first));
    await _settleHaptics(tester);
    expect(shell.controller.index, 1);
    expect(pulses, hasLength(1));
    expect(pulses.single.arguments, {
      'type': 'HapticFeedbackType.selectionClick',
    });

    elapsed += const Duration(milliseconds: 100);
    await tester.tapAt(tester.getCenter(cpu.first));
    await _settleHaptics(tester);
    expect(pulses, hasLength(1));

    elapsed += const Duration(milliseconds: 100);
    await tester.binding.handlePopRoute();
    await _settleHaptics(tester);
    expect(shell.controller.index, 0);
    expect(pulses, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'preview taps tick but preference and telemetry updates stay quiet',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bridge = FakeBridge();
      final store = MioStore(bridge: bridge);
      addTearDown(store.dispose);
      await store.init();
      await tester.pumpWidget(
        PrismApp(
          debugShowCheckedModeBanner: false,
          home: ViewScope(
            size: const Size(420, 900),
            isMobile: true,
            child: SingleChildScrollView(child: ThemeLivePreview(store: store)),
          ),
        ),
      );
      await _settleHaptics(tester);
      final destinations = find.descendant(
        of: find.byType(MiniScreen),
        matching: find.byType(GestureDetector),
      );
      expect(pulses, isEmpty);

      await tester.tap(destinations.at(1));
      await _settleHaptics(tester);
      expect(tester.widget<MiniScreen>(find.byType(MiniScreen)).selected, 1);
      expect(pulses, hasLength(1));

      elapsed += const Duration(milliseconds: 100);
      await tester.tap(destinations.at(1));
      await _settleHaptics(tester);
      expect(pulses, hasLength(1));

      await store.setPref('tabAnimation', 'fade');
      await _settleHaptics(tester);
      expect(tester.widget<MiniScreen>(find.byType(MiniScreen)).selected, 2);
      bridge.emit('frame', {'ts': 2, 'battery': <String, dynamic>{}});
      await _settleHaptics(tester);
      expect(pulses, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ordinary scrolling and automatic refresh do not vibrate', (
    tester,
  ) async {
    final bridge = FakeBridge();
    final store = await _openHapticApp(tester, bridge);
    expect(pulses, isEmpty);

    await tester.drag(find.byType(RefreshScrollView), const Offset(0, -280));
    await _settleHaptics(tester);
    bridge.emit('frame', {'ts': 2, 'battery': <String, dynamic>{}});
    await store.refresh(force: false);
    await _settleHaptics(tester);
    expect(pulses, isEmpty);
    expect(
      bridge.calls.where((call) => call.method == 'forceRefresh'),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('automatic onboarding stays quiet and manual reopening ticks', (
    tester,
  ) async {
    final store = await _openHapticApp(
      tester,
      FakeBridge(),
      onboardDone: false,
    );
    expect(find.byType(MioOnboardingSheet), findsOneWidget);
    expect(pulses, isEmpty);

    Navigator.of(tester.element(find.byType(MioOnboardingSheet))).pop();
    await _settleHaptics(tester);
    unawaited(
      showMioOnboardingSheet(mioRootNavigatorKey.currentContext!, store),
    );
    await _settleHaptics(tester);
    expect(find.byType(MioOnboardingSheet), findsOneWidget);
    expect(pulses, hasLength(1));
    expect(tester.takeException(), isNull);
  });
}
