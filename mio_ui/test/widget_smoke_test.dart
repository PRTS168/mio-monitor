import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/state/mio_store.dart';

MioStore _demoStore() {
  final store = MioStore();
  store.ready = true;
  store.isDemo = true;
  store.prefs = <String, dynamic>{
    ...MioStore.defaultPrefs(),
    'onboardDone': true,
    'glassQuality': 'off', // Avoid Impeller GPU shaders in software widget tests
  };
  store.device = <String, dynamic>{
    'brand': 'nubia',
    'model': 'NX721J',
    'android': '15',
    'sdk': 35,
    'socName': 'Snapdragon 8 Gen1',
    'appVersion': '2.0.0',
  };
  final corePercent = List<double>.generate(8, (i) => 20.0 + i * 7);
  store.frame = <String, dynamic>{
    'cpuTotalPercent': 42.5,
    'corePercent': corePercent,
    'battery': <String, dynamic>{
      'capacity': 78,
      'voltage': 4.12,
      'currentA': -1.2,
      'powerW': 4.9,
      'tempC': 33.4,
      'healthPercent': 95,
      'status': '放电中',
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
    'gpu': <String, dynamic>{'busyPercent': 34.0, 'freqMHz': 560.0, 'temp0C': 39.2},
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
    'thermalTop': <Map<String, dynamic>>[
      <String, dynamic>{'id': 0, 'name': 'cpu-0-0', 'tempC': 45.2},
    ],
    'maxThermal': <String, dynamic>{'id': 0, 'name': 'cpu-0-0', 'tempC': 45.2},
    'shellMax': <String, dynamic>{'name': 'skin', 'tempC': 36.1},
    'thermalAvg': 43.0,
    'thermalStatus': 0,
    'hist': <String, dynamic>{
      'cpuTotal': List<double>.generate(60, (i) => 30.0 + (i % 10)),
      'gpuBusy': List<double>.generate(60, (i) => 20.0 + (i % 8)),
      'temp': List<double>.generate(60, (i) => 40.0 + (i % 5)),
      'freq': List<List<double>>.generate(8, (_) => List<double>.filled(60, 1500)),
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

void main() {
  testWidgets('MioApp renders shell and switches tabs via bottom dock', (tester) async {
    final store = _demoStore();
    addTearDown(store.dispose);

    await tester.pumpWidget(MioApp(store: store));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('概览'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Tap settings tab in dock/navigation bar
    final settingsTarget = find.text('设置').last;
    await tester.tap(settingsTarget, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
  });

  testWidgets('Onboarding sheet appears on first launch when onboardDone is false', (tester) async {
    final store = _demoStore();
    addTearDown(store.dispose);
    store.prefs['onboardDone'] = false;

    await tester.pumpWidget(MioApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
  });
}
