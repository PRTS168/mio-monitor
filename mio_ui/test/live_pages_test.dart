import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/pages/monitor_page.dart';
import 'package:mio_ui/pages/remote_device_page.dart';
import 'package:mio_ui/pages/sensors_page.dart';
import 'package:mio_ui/pages/settings_page.dart';
import 'package:mio_ui/pages/dashboard_page.dart';
import 'package:mio_ui/shell/mio_shell.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_overlays.dart';
import 'package:mio_ui/ui/mio_widgets.dart';
import 'support/fake_bridge.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 180));
  }
}

Future<MioStore> start(WidgetTester tester, FakeBridge bridge) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MioStore(bridge: bridge);
  addTearDown(store.dispose);
  await store.init();
  await tester.pumpWidget(MioApp(store: store));
  await settle(tester);
  return store;
}

Map<String, dynamic> remote(double cpu) => {
  'devices': [
    {
      'key': 'one',
      'host': '192.168.1.2',
      'port': 45810,
      'state': 'ONLINE',
      'info': {'name': 'Live device'},
      'snap': {'cpuTotal': cpu, 'battery': <String, dynamic>{}},
    },
  ],
};

void main() {
  testWidgets('an already-open monitor and remote detail receive new events', (
    tester,
  ) async {
    final bridge = FakeBridge();
    final store = await start(tester, bridge);
    mioPushFullPage(MonitorPage(store: store));
    await settle(tester);
    bridge.emit('remote', remote(12));
    await settle(tester);
    expect(find.text('Live device'), findsOneWidget);
    mioPushFullPage(RemoteDevicePage(store: store, deviceKey: 'one'));
    await settle(tester);
    expect(find.text('12.0'), findsWidgets);
    bridge.emit('remote', remote(77));
    await settle(tester);
    expect(find.text('77.0'), findsWidgets);
    expect(find.text('12.0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'asynchronously enumerated sensors appear without another interaction',
    (tester) async {
      final bridge = FakeBridge();
      final store = await start(tester, bridge);
      final sensors = Completer<dynamic>();
      bridge.handler = (method, args) => method == 'getSensorsList'
          ? sensors.future
          : bridge.defaultResult(method, args);
      mioPushFullPage(SensorsPage(store: store));
      await settle(tester);
      expect(find.text('正在读取系统传感器列表…'), findsOneWidget);
      sensors.complete([
        {
          'type': 1,
          'name': 'Async sensor',
          'stringType': 'android.sensor.accelerometer',
        },
      ]);
      await settle(tester);
      expect(find.text('Async sensor'), findsOneWidget);
      expect(find.text('正在读取系统传感器列表…'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('settings appearance-independent toggles track store updates', (
    tester,
  ) async {
    final bridge = FakeBridge();
    final store = await start(tester, bridge);
    mioPushFullPage(SettingsPage(store: store));
    await settle(tester);
    expect(
      tester
          .widget<SegmentedControl<String>>(
            find.byType(SegmentedControl<String>),
          )
          .value,
      'medium',
    );
    await store.setPref('artworkSize', 'off');
    await settle(tester);
    expect(
      tester
          .widget<SegmentedControl<String>>(
            find.byType(SegmentedControl<String>),
          )
          .value,
      'off',
    );
  });

  testWidgets(
    'snapshot chart preserves all historical points across live ticks',
    (tester) async {
      Widget chart(String signature, List<double> values) => Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 300,
            child: MioSnapshotChart(
              values: values,
              signature: signature,
              color: const Color(0xFF123456),
            ),
          ),
        ),
      );
      await tester.pumpWidget(chart('hour-a', [20, 60, 40]));
      final oldState = tester.state(find.byType(LineChart));
      final paint = tester
          .widget<CustomPaint>(find.byType(CustomPaint).first)
          .painter!;
      final dynamic original = paint;
      final heights = List<double>.from(original.heights as List);
      for (var i = 0; i < 120; i++) {
        await tester.pumpWidget(chart('hour-a', [20, 60, 40]));
      }
      expect(tester.state(find.byType(LineChart)), same(oldState));
      final dynamic current = tester
          .widget<CustomPaint>(find.byType(CustomPaint).first)
          .painter!;
      expect(current.heights, heights);
      await tester.pumpWidget(chart('hour-b', [20, 55, 42]));
      expect(tester.state(find.byType(LineChart)), isNot(same(oldState)));
      expect(tester.widget<LineChart>(find.byType(LineChart)).capacity, 3);
    },
  );

  testWidgets(
    'missing battery and thermal data display unavailable instead of zero',
    (tester) async {
      final bridge = FakeBridge();
      await start(tester, bridge);
      expect(find.text('状态未知'), findsWidgets);
      expect(find.text('0.0 W'), findsNothing);
      expect(find.text('0.0 V · 0.00 A'), findsNothing);
      expect(mioThermalStatusText(null), '未提供');
      expect(mioThermalStatusText(0), '正常');
      expect(mioThermalStatusText(6), '关机保护');
    },
  );

  testWidgets(
    'nonadjacent tab swaps preserve the existing page and scroll state',
    (tester) async {
      await start(tester, FakeBridge());
      final page = find.descendant(
        of: find.byType(DashboardPage),
        matching: find.byType(MioPageScaffold),
      );
      final oldState = tester.state(page);
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(DashboardPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      scroll.position.jumpTo(180);
      await tester.pump();
      final controller = tester
          .widget<MioShell>(find.byType(MioShell))
          .controller;
      for (final index in [4, 1, 0]) {
        controller.goTo(index);
        await settle(tester);
      }
      expect(tester.state(page), same(oldState));
      expect(scroll.position.pixels, 180);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('system disable animations jumps tabs with app preference off', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final store = await start(tester, FakeBridge());
    expect(store.reduceMotion, isFalse);
    final controller = tester
        .widget<MioShell>(find.byType(MioShell))
        .controller;
    controller.goTo(4);
    await tester.pump();
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 4);
    expect(tester.takeException(), isNull);
  });
}
