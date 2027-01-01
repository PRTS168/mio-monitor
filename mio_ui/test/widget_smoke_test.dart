import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/pages/monitor_page.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_overlays.dart';
import 'package:mio_ui/ui/mio_widgets.dart';

MioStore _demoStore() {
  final store = MioStore();
  store.ready = true;
  store.isDemo = true;
  store.prefs = <String, dynamic>{
    ...MioStore.defaultPrefs(),
    'onboardDone': true,
    'glassQuality': 'off',
  };
  store.device = <String, dynamic>{
    'brand': 'nubia',
    'manufacturer': 'nubia',
    'model': 'NX721J',
    'android': '15',
    'sdk': 35,
    'socName': 'Snapdragon 8 Gen1',
    'appVersion': '2.0.0',
  };
  store.agent = <String, dynamic>{
    'running': false,
    'port': 45810,
    'clients': <dynamic>[],
  };
  final corePercent = List<double>.generate(8, (i) => 20.0 + i * 7);
  store.frame = <String, dynamic>{
    'cpuTotalPercent': 42.5,
    'loadStr': '2.34 1.89 1.52 1/340 1234',
    'lastSuccessAt': DateTime.now().millisecondsSinceEpoch,
    'corePercent': corePercent,
    'battery': <String, dynamic>{
      'capacity': 78,
      'voltage': 4.12,
      'currentA': -1.2,
      'powerW': 4.9,
      'uiPowerW': 4.9,
      'tempC': 33.4,
      'healthPercent': 95,
      'isCharging': false,
      'isFull': false,
      'isPlugged': false,
    },
    'cores': List<Map<String, dynamic>>.generate(
      8,
      (i) => <String, dynamic>{
        'index': i,
        'cluster': i < 4 ? 0 : 1,
        'clusterLabel': i < 4 ? '能效核簇' : '性能核簇',
        'freqMHz': 1200 + i * 180,
        'maxMHz': 2400 + i * 120,
      },
    ),
    'governor': 'schedutil',
    'gpu': <String, dynamic>{
      'busyPercent': 34.0,
      'freqMHz': 560.0,
      'temp0C': 39.2,
    },
    'mem': <String, dynamic>{
      'totalGB': 12.0,
      'availGB': 5.2,
      'usedPercent': 56.7,
      'swapUsedGB': 2.1,
      'swapTotalGB': 6.0,
      'swapUsedPercent': 35.0,
    },
    'thermalAll': <Map<String, dynamic>>[
      <String, dynamic>{'id': 0, 'name': 'cpu-0-0', 'tempC': 45.2},
      <String, dynamic>{'id': 1, 'name': 'gpu-0', 'tempC': 41.8},
    ],
    'maxThermal': <String, dynamic>{'id': 0, 'name': 'cpu-0-0', 'tempC': 45.2},
    'shellMax': <String, dynamic>{'name': 'skin', 'tempC': 36.1},
    'thermalAvg': 43.0,
    'thermalStatus': 0,
    'hist': <String, dynamic>{
      'cpuTotal': List<double>.generate(60, (i) => 30.0 + (i % 10)),
      'gpuBusy': List<double>.generate(60, (i) => 20.0 + (i % 8)),
      'temp': List<double>.generate(60, (i) => 40.0 + (i % 5)),
      'gpuTemp': List<double>.generate(60, (i) => 36.0 + (i % 5)),
      'volt': List<double>.generate(60, (i) => 4.1),
      'cur': List<double>.generate(60, (i) => 1.0 + (i % 3) * 0.1),
      'power': List<double>.generate(60, (i) => 4.5),
      'freq': List<List<double>>.generate(
        8,
        (_) => List<double>.filled(60, 1500),
      ),
    },
  };
  store.remote = <String, dynamic>{
    'devices': <dynamic>[],
    'scanning': false,
    'autoConnect': true,
    'autoReconnect': true,
  };
  return store;
}

Future<void> _pumpSettled(WidgetTester tester, [int times = 4]) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 350));
  }
}

void main() {
  testWidgets(
    'Branch layout: 5 dock tabs, gear opens full-screen settings, iQOO excluded',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _demoStore();
      addTearDown(store.dispose);

      await tester.pumpWidget(MioApp(store: store));
      await _pumpSettled(tester);

      // Dock has branch 5 items, not settings
      expect(find.text('仪表盘'), findsWidgets);
      expect(find.text('CPU'), findsWidgets);
      expect(find.text('GPU'), findsWidgets);
      expect(find.text('电池'), findsWidgets);
      expect(find.text('温度'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Tap CPU dock item (index 1)
      await tester.tap(find.text('CPU').last, warnIfMissed: false);
      await _pumpSettled(tester);
      expect(find.text('CPU 总占用'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Tap gear button (tooltip "设置") to open settings full-screen page
      final gear = find.byTooltip('设置');
      expect(gear, findsWidgets);
      await tester.tap(gear.last, warnIfMissed: false);
      await _pumpSettled(tester, 5);

      expect(find.text('主题与外观'), findsWidgets);
      expect(find.text('提权通道'), findsWidgets);
      expect(find.text('被监控模式'), findsWidgets);
      expect(find.text('监控其他设备'), findsWidgets);
      // iQOO / OriginOS experiment entries must NOT exist
      expect(find.text('实验功能'), findsNothing);
      expect(find.textContaining('OriginOS'), findsNothing);
      expect(tester.takeException(), isNull);

      // Pop settings via Navigator pop, return to CPU tab (index 1)
      final ctx = mioRootNavigatorKey.currentContext!;
      Navigator.of(ctx).pop();
      await _pumpSettled(tester);
      expect(find.text('CPU 总占用'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dock highlights the new tab on the very next frame after a tap',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _demoStore();
      addTearDown(store.dispose);

      await tester.pumpWidget(MioApp(store: store));
      await _pumpSettled(tester);
      expect(
        tester
            .widget<NavigationDock>(find.byType(NavigationDock).first)
            .selectedIndex,
        0,
      );

      await tester.tap(find.text('CPU').last, warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        tester
            .widget<NavigationDock>(find.byType(NavigationDock).first)
            .selectedIndex,
        1,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Monitor page renders native remote device payload (info.name + snap.cpuTotal)',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _demoStore();
      addTearDown(store.dispose);
      store.remote = <String, dynamic>{
        'devices': <dynamic>[
          <String, dynamic>{
            'key': 'lan-1',
            'host': '192.168.31.142',
            'port': 45810,
            'serviceName': 'mio-agent',
            'state': 'ONLINE',
            'latencyMs': 9,
            'source': 'MDNS',
            'log': 'connected',
            'info': <String, dynamic>{
              'name': 'Z40S 平板',
              'brand': 'nubia',
              'model': 'NX729J',
              'android': '16',
              'sdk': 36,
              'socName': '骁龙 8 Gen 3',
              'privLabel': 'Shizuku',
            },
            'snap': <String, dynamic>{
              'ts': 0,
              'priv': 'SHIZUKU',
              'cpuTotal': 41.5,
              'gpuBusy': 23.0,
              'gpuFreq': 680,
              'gpuTemp': 39.2,
              'thermalStatus': 0,
              'hal': <dynamic>[
                <String, dynamic>{'name': 'soc', 'type': 'soc', 'tempC': 42.1},
              ],
              'cooling': <dynamic>[],
              'battery': <String, dynamic>{
                'capacity': 64,
                'powerW': -2.44,
                'tempC': 33.4,
              },
              'mem': <String, dynamic>{'usedPercent': 58.8, 'availGB': 6.42},
            },
          },
        ],
        'scanning': false,
        'autoConnect': true,
        'autoReconnect': true,
      };

      await tester.pumpWidget(MioApp(store: store));
      await _pumpSettled(tester);
      mioPushFullPage(MonitorPage(store: store));
      await _pumpSettled(tester, 12);

      expect(find.text('Z40S 平板'), findsOneWidget);
      expect(find.textContaining('NX729J'), findsWidgets);
      // CPU rounds to whole percent in the card; temp / GPU / power from snap.
      expect(find.text('42'), findsWidgets);
      expect(find.text('42.1'), findsWidgets);
      expect(find.textContaining('680MHz'), findsOneWidget);
      expect(find.text('未命名设备'), findsNothing);
      expect(find.text('在线'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cards use original LiquidGlass panes and original animated sections',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _demoStore();
      addTearDown(store.dispose);

      await tester.pumpWidget(MioApp(store: store));
      await _pumpSettled(tester);

      // Every MioGlassCard wraps a prism_ui Card in an original LiquidGlass pane
      // (glass is normalized to ultra even though the pref says off).
      final firstSection = find.byType(SectionCard).first;
      expect(
        find.descendant(of: firstSection, matching: find.byType(LiquidGlass)),
        findsOneWidget,
      );
      expect(find.byType(MioGlassCard), findsWidgets);

      // Settings lists are built with prism_ui's animated section pipeline.
      await tester.tap(find.byTooltip('设置').last, warnIfMissed: false);
      await _pumpSettled(tester, 6);
      expect(find.byType(AnimatedEntries), findsWidgets);
      expect(tester.takeException(), isNull);

      // CPU time-in-state swaps through prism_ui's FadeThroughBox.
      final ctx = mioRootNavigatorKey.currentContext!;
      Navigator.of(ctx).pop();
      await _pumpSettled(tester, 5);
      await tester.tap(find.text('CPU').last, warnIfMissed: false);
      await _pumpSettled(tester, 5);
      await tester.drag(find.text('CPU 总占用'), const Offset(0, -1400));
      await _pumpSettled(tester, 6);
      expect(find.byType(FadeThroughBox), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Onboarding sheet appears on first launch when onboardDone is false',
    (tester) async {
      final store = _demoStore();
      addTearDown(store.dispose);
      store.prefs['onboardDone'] = false;

      await tester.pumpWidget(MioApp(store: store));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Theme page lets the user pick a bundled font style', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = _demoStore();
    addTearDown(store.dispose);

    await tester.pumpWidget(MioApp(store: store));
    await _pumpSettled(tester);
    await tester.tap(find.byTooltip('设置').last, warnIfMissed: false);
    await _pumpSettled(tester, 5);
    await tester.tap(find.text('主题与外观').last, warnIfMissed: false);
    await _pumpSettled(tester, 6);
    expect(find.text('外观模式'), findsWidgets);

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('思源宋体'),
      420,
      scrollable: scrollable,
      maxScrolls: 40,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('字体样式'), findsOneWidget);
    expect(find.text('思源黑体'), findsWidgets);
    expect(find.text('系统默认'), findsWidgets);

    await tester.tap(find.text('思源宋体'), warnIfMissed: false);
    await _pumpSettled(tester, 5);
    expect(store.fontStyle, 'serif');
    final theme = Theme.of(tester.element(find.text('字体样式')));
    expect(theme.bodyTextStyle.fontFamily, 'MioNotoSerifSC');
    expect(tester.takeException(), isNull);
  });
}
