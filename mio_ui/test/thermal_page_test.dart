import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/pages/thermal_explanations.dart';
import 'package:mio_ui/pages/thermal_page.dart';
import 'package:mio_ui/shell/mio_shell.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'support/fake_bridge.dart';

Future<FakeBridge> openThermal(
  WidgetTester tester,
  Map<String, dynamic> frame, {
  Size size = const Size(360, 800),
  double textScale = 1.5,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final bridge = FakeBridge();
  bridge.handler = (method, args) {
    final result = bridge.defaultResult(method, args);
    if (method == 'getBootstrap') {
      return {
        ...result as Map<String, dynamic>,
        'prefs': {
          'onboardDone': true,
          'customTextScale': true,
          'textScale': textScale,
        },
        'frame': {'ts': 1, ...frame},
      };
    }
    return result;
  };
  final store = MioStore(bridge: bridge);
  addTearDown(store.dispose);
  await store.init();
  await tester.pumpWidget(MioApp(store: store));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 180));
  }
  tester.widget<MioShell>(find.byType(MioShell)).controller.goTo(4);
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 180));
  }
  return bridge;
}

Future<void> tapThermalDetail(WidgetTester tester, String key) async {
  final note = find.byKey(ValueKey(key));
  final scrollable = find
      .descendant(
        of: find.byType(ThermalPage),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(note, 180, scrollable: scrollable);
  await tester.pump();
  final label = find.descendant(of: note, matching: find.byType(Text)).first;
  await Scrollable.ensureVisible(tester.element(label), alignment: 0.5);
  await tester.pump();
  expect(label.hitTestable(), findsOneWidget);
  await tester.tap(label);
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 180));
  }
}

List<String> thermalSensorOrder(WidgetTester tester) {
  const prefix = 'thermal-note-sensor:';
  final rows = find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith(prefix);
  });
  return tester
      .widgetList<Widget>(rows)
      .map(
        (widget) =>
            (widget.key as ValueKey<String>).value.substring(prefix.length),
      )
      .toList();
}

void main() {
  testWidgets(
    'HAL-only temperatures remain visible without claiming junction temperature',
    (tester) async {
      await openThermal(tester, {
        'battery': {'tempC': 31},
        'thermalStatus': 0,
        'halTemps': [
          {
            'name': 'vendor_sensor_with_a_very_long_name_to_check_wrapping',
            'type': 0,
            'tempC': 58.2,
          },
          {'name': 'usb-port', 'type': 4, 'tempC': 0},
        ],
      });
      expect(find.text('最高可读温区'), findsOneWidget);
      expect(find.text('58.2'), findsOneWidget);
      expect(find.text('温度传感器'), findsOneWidget);
      for (final text in ['最高结温', '平均', '距温度红线', '热缓解动作', '未解锁全部内核热区']) {
        expect(find.text(text), findsNothing);
      }
      final note = mioThermalSensorNote(
        'vendor_sensor_with_a_very_long_name_to_check_wrapping',
      );
      expect(find.text(note), findsNothing);
      await tapThermalDetail(
        tester,
        'thermal-note-sensor:系统:vendor_sensor_with_a_very_long_name_to_check_wrapping',
      );
      expect(find.text(note), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long cooling names wrap and expose state without a throttle percentage',
    (tester) async {
      await openThermal(tester, {
        'battery': {'tempC': 30},
        'thermalStatus': 2,
        'cooling': [
          {
            'id': 0,
            'name': 'vendor_cpu_cooling_device_with_a_very_long_driver_name',
            'cur': 2,
            'max': 7,
          },
        ],
      });
      final disclosure = find.text('冷却设备 · 1 项状态非零');
      await tester.ensureVisible(disclosure);
      await tester.tap(disclosure);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(find.text('2 / 7'), findsOneWidget);
      expect(find.text('非零项数：当前状态大于 0 的设备数。'), findsOneWidget);
      final note = mioCoolingStateNote(true);
      expect(find.text(note), findsNothing);
      await tapThermalDetail(tester, 'thermal-note-cooling:0');
      expect(find.text(note), findsOneWidget);
      await tapThermalDetail(tester, 'thermal-note-cooling:0');
      expect(find.text(note), findsNothing);
      expect(find.text('驱动状态值不代表实际降频比例。'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('overview explanations open and close independently', (
    tester,
  ) async {
    await openThermal(tester, {
      'battery': {'tempC': 31},
      'thermalStatus': 0,
      'thermalAll': [
        {'id': 1, 'name': 'vendor-sensor', 'tempC': 48},
      ],
    });
    final highest =
        '本次可读取的温区中，数值最高的一项。\n'
        '${mioThermalSensorNote('vendor-sensor')}';
    const battery = '电池温度表示电池监测接口上报的温度，单位为摄氏度（°C）。';
    final status = mioThermalStatusNote(0);
    for (final explanation in [highest, battery, status]) {
      expect(find.text(explanation), findsNothing);
    }

    await tapThermalDetail(tester, 'thermal-note-highest');
    expect(find.text(highest), findsOneWidget);
    expect(find.text(battery), findsNothing);
    expect(find.text(status), findsNothing);

    await tapThermalDetail(tester, 'thermal-note-battery');
    expect(find.text(highest), findsOneWidget);
    expect(find.text(battery), findsOneWidget);
    await tapThermalDetail(tester, 'thermal-note-highest');
    expect(find.text(highest), findsNothing);
    expect(find.text(battery), findsOneWidget);

    await tapThermalDetail(tester, 'thermal-note-status');
    expect(find.text(status), findsOneWidget);
    expect(find.text(battery), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'CPU sensor definitions use a compact disclosure with keyboard support',
    (tester) async {
      await openThermal(
        tester,
        {
          'thermalAll': [
            {'id': 1, 'name': 'cpu-0-1', 'tempC': 48},
          ],
        },
        size: const Size(320, 800),
        textScale: 1.4,
      );
      final sensor = find.byKey(const ValueKey('thermal-note-sensor:内核:1'));
      final disclosure = find.descendant(
        of: sensor,
        matching: find.byKey(const ValueKey('thermal-note-disclosure')),
      );
      final expandedSemantics = find.descendant(
        of: sensor,
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.expanded != null,
        ),
      );
      final note = mioThermalSensorNote('cpu-0-1');
      expect(
        MediaQuery.textScalerOf(tester.element(sensor)).scale(10),
        closeTo(14, 0.01),
      );
      expect(find.text(note), findsNothing);
      expect(find.text('释义'), findsNothing);
      expect(find.text('收起'), findsNothing);
      expect(
        tester.getSize(expandedSemantics).height,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester.widget<Semantics>(expandedSemantics).properties.expanded,
        isFalse,
      );
      expect(
        tester.widget<Semantics>(expandedSemantics).properties.hint,
        '展开释义',
      );
      await tester.ensureVisible(disclosure);
      await tester.tap(disclosure);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(find.text(note), findsOneWidget);
      expect(note, contains('中央处理器'));
      expect(note, contains('核心编号'));
      expect(find.text('释义'), findsNothing);
      expect(find.text('收起'), findsNothing);
      expect(
        tester.widget<Semantics>(expandedSemantics).properties.expanded,
        isTrue,
      );
      expect(
        tester.widget<Semantics>(expandedSemantics).properties.hint,
        '收起释义',
      );
      Focus.of(tester.element(disclosure)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(find.text(note), findsNothing);
      expect(disclosure, findsOneWidget);
      expect(find.text('释义'), findsNothing);
      expect(find.text('收起'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('open overview definitions follow the live value', (
    tester,
  ) async {
    final bridge = await openThermal(tester, {
      'thermalStatus': 0,
      'thermalAll': [
        {'id': 1, 'name': 'cpu-0-1', 'tempC': 48},
        {'id': 2, 'name': 'gpu-thermal', 'tempC': 40},
      ],
    });
    await tapThermalDetail(tester, 'thermal-note-highest');
    await tapThermalDetail(tester, 'thermal-note-status');
    final cpuNote =
        '本次可读取的温区中，数值最高的一项。\n'
        '${mioThermalSensorNote('cpu-0-1')}';
    final gpuNote =
        '本次可读取的温区中，数值最高的一项。\n'
        '${mioThermalSensorNote('gpu-thermal')}';
    expect(find.text(cpuNote), findsOneWidget);
    expect(find.text(mioThermalStatusNote(0)), findsOneWidget);
    bridge.emit('frame', {
      'ts': 2,
      'thermalStatus': 2,
      'thermalAll': [
        {'id': 1, 'name': 'cpu-0-1', 'tempC': 42},
        {'id': 2, 'name': 'gpu-thermal', 'tempC': 50},
      ],
    });
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    expect(find.text(cpuNote), findsNothing);
    expect(find.text(gpuNote), findsOneWidget);
    expect(find.text(mioThermalStatusNote(0)), findsNothing);
    expect(find.text(mioThermalStatusNote(2)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'expanded sensor list exposes independent notes with long names and large text',
    (tester) async {
      const longName =
          'vendor_sensor_with_a_very_long_name_to_check_its_explanation';
      final explanation = mioThermalSensorNote(longName);
      final neighborExplanation = mioThermalSensorNote('vendor-7');
      await openThermal(tester, {
        'thermalAll': [
          for (var i = 0; i < 8; i++)
            {'id': i, 'name': i == 6 ? longName : 'vendor-$i', 'tempC': 50 - i},
        ],
      });
      expect(
        find.byKey(const ValueKey('thermal-note-sensor:内核:6')),
        findsNothing,
      );
      expect(find.text(explanation), findsNothing);
      final showAll = find.text('查看全部 8 个传感器');
      final scrollable = find
          .descendant(
            of: find.byType(ThermalPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(showAll, 180, scrollable: scrollable);
      await tester.pump();
      await Scrollable.ensureVisible(tester.element(showAll), alignment: 0.5);
      await tester.pump();
      expect(showAll.hitTestable(), findsOneWidget);
      await tester.tap(showAll);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }

      await tapThermalDetail(tester, 'thermal-note-sensor:内核:6');
      final sixth = find.byKey(const ValueKey('thermal-note-sensor:内核:6'));
      final seventh = find.byKey(const ValueKey('thermal-note-sensor:内核:7'));
      expect(
        find.descendant(of: sixth, matching: find.text(explanation)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: seventh, matching: find.text(neighborExplanation)),
        findsNothing,
      );
      expect(find.text(longName), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tapThermalDetail(tester, 'thermal-note-sensor:内核:7');
      expect(
        find.descendant(of: sixth, matching: find.text(explanation)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: seventh, matching: find.text(neighborExplanation)),
        findsOneWidget,
      );
      await tapThermalDetail(tester, 'thermal-note-sensor:内核:6');
      expect(
        find.descendant(of: sixth, matching: find.text(explanation)),
        findsNothing,
      );
      expect(
        find.descendant(of: seventh, matching: find.text(neighborExplanation)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an expanded explanation freezes order until it is collapsed', (
    tester,
  ) async {
    List<Map<String, dynamic>> zones({bool reordered = false}) => [
      for (var i = 0; i < 7; i++)
        {
          'id': i,
          'name': 'vendor-$i',
          'tempC': reordered && i == 5 ? 43 : 50 - i,
        },
    ];
    final bridge = await openThermal(tester, {'thermalAll': zones()});
    final showAll = find.text('查看全部 7 个传感器');
    final scrollable = find
        .descendant(
          of: find.byType(ThermalPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(showAll, 180, scrollable: scrollable);
    await tester.pump();
    await Scrollable.ensureVisible(tester.element(showAll), alignment: 0.5);
    await tester.pump();
    expect(showAll.hitTestable(), findsOneWidget);
    await tester.tap(showAll);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }

    final explanation = mioThermalSensorNote('vendor-5');
    final neighborExplanation = mioThermalSensorNote('vendor-6');
    final sensor = find.byKey(const ValueKey('thermal-note-sensor:内核:5'));
    final neighbor = find.byKey(const ValueKey('thermal-note-sensor:内核:6'));
    await tapThermalDetail(tester, 'thermal-note-sensor:内核:5');
    expect(
      find.descendant(of: sensor, matching: find.text(explanation)),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(sensor).dy,
      lessThan(tester.getTopLeft(neighbor).dy),
    );
    final expandedTop = tester.getTopLeft(sensor).dy;

    bridge.emit('frame', {'ts': 2, 'thermalAll': zones(reordered: true)});
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    expect(
      tester.getTopLeft(sensor).dy,
      lessThan(tester.getTopLeft(neighbor).dy),
    );
    expect(tester.getTopLeft(sensor).dy, closeTo(expandedTop, 0.1));
    expect(
      find.descendant(of: sensor, matching: find.text('43.0 °C')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sensor, matching: find.text(explanation)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: neighbor, matching: find.text(neighborExplanation)),
      findsNothing,
    );

    bridge.emit('frame', {'ts': 3, 'thermalAll': zones(reordered: true)});
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    expect(
      tester.getTopLeft(sensor).dy,
      lessThan(tester.getTopLeft(neighbor).dy),
    );
    expect(
      find.descendant(of: sensor, matching: find.text(explanation)),
      findsOneWidget,
    );
    await tapThermalDetail(tester, 'thermal-note-sensor:内核:5');
    expect(
      find.descendant(of: sensor, matching: find.text(explanation)),
      findsNothing,
    );
    expect(
      tester.getTopLeft(sensor).dy,
      greaterThan(tester.getTopLeft(neighbor).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('sensor order stays frozen until every explanation is closed', (
    tester,
  ) async {
    final bridge = await openThermal(tester, {
      'thermalAll': [
        {'id': 1, 'name': 'cpu-0-1', 'tempC': 48},
        {'id': 2, 'name': 'gpu-thermal', 'tempC': 45},
        {'id': 3, 'name': 'battery-therm', 'tempC': 40},
      ],
    });
    await tapThermalDetail(tester, 'thermal-note-sensor:内核:1');
    await tapThermalDetail(tester, 'thermal-note-sensor:内核:2');
    bridge.emit('frame', {
      'ts': 2,
      'thermalAll': [
        {'id': 1, 'name': 'cpu-0-1', 'tempC': 35},
        {'id': 2, 'name': 'gpu-thermal', 'tempC': 40},
        {'id': 3, 'name': 'battery-therm', 'tempC': 60},
      ],
    });
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    expect(thermalSensorOrder(tester), ['内核:1', '内核:2', '内核:3']);
    final highest = find.byKey(const ValueKey('thermal-note-highest'));
    expect(
      find.descendant(of: highest, matching: find.text('60.0')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: highest, matching: find.text('battery-therm')),
      findsOneWidget,
    );

    await tapThermalDetail(tester, 'thermal-note-sensor:内核:1');
    expect(thermalSensorOrder(tester), ['内核:1', '内核:2', '内核:3']);
    expect(find.text(mioThermalSensorNote('cpu-0-1')), findsNothing);
    expect(find.text(mioThermalSensorNote('gpu-thermal')), findsOneWidget);
    bridge.emit('frame', {
      'ts': 3,
      'thermalAll': [
        {'id': 1, 'name': 'cpu-0-1', 'tempC': 30},
        {'id': 2, 'name': 'gpu-thermal', 'tempC': 70},
        {'id': 3, 'name': 'battery-therm', 'tempC': 65},
      ],
    });
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    expect(thermalSensorOrder(tester), ['内核:1', '内核:2', '内核:3']);
    await tapThermalDetail(tester, 'thermal-note-sensor:内核:2');
    expect(thermalSensorOrder(tester), ['内核:2', '内核:3', '内核:1']);
    expect(find.text(mioThermalSensorNote('gpu-thermal')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'frozen sensor order appends arrivals and removes missing readings',
    (tester) async {
      List<Map<String, dynamic>> zones() => [
        for (var i = 0; i < 7; i++)
          {'id': i, 'name': 'vendor-$i', 'tempC': 50 - i},
      ];
      final bridge = await openThermal(tester, {'thermalAll': zones()});
      await tapThermalDetail(tester, 'thermal-note-sensor:内核:5');
      bridge.emit('frame', {
        'ts': 2,
        'thermalAll': [
          ...zones(),
          {'id': 7, 'name': 'vendor-new', 'tempC': 80},
        ],
        'halTemps': [
          {'name': 'hal-new', 'type': 0, 'tempC': 90},
        ],
      });
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(thermalSensorOrder(tester), [for (var i = 0; i < 6; i++) '内核:$i']);
      final highest = find.byKey(const ValueKey('thermal-note-highest'));
      expect(
        find.descendant(of: highest, matching: find.text('90.0')),
        findsOneWidget,
      );
      final showAll = find.text('查看全部 9 个传感器');
      await tester.ensureVisible(showAll);
      await Scrollable.ensureVisible(tester.element(showAll), alignment: 0.5);
      await tester.pump();
      expect(showAll.hitTestable(), findsOneWidget);
      await tester.tap(showAll);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(thermalSensorOrder(tester), [
        for (var i = 0; i < 7; i++) '内核:$i',
        '系统:hal-new',
        '内核:7',
      ]);

      final updatedZones = [
        for (final zone in zones())
          if (zone['id'] != 1)
            {
              ...zone,
              if (zone['id'] == 5) 'tempC': 34,
              if (zone['id'] == 6) 'tempC': 100,
            },
        {'id': 7, 'name': 'vendor-new', 'tempC': 80},
      ];
      bridge.emit('frame', {
        'ts': 3,
        'thermalAll': updatedZones,
        'halTemps': <Map<String, dynamic>>[],
      });
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(thermalSensorOrder(tester), [
        '内核:0',
        '内核:2',
        '内核:3',
        '内核:4',
        '内核:5',
        '内核:6',
        '内核:7',
      ]);
      expect(find.text('vendor-1'), findsNothing);
      expect(find.text('hal-new'), findsNothing);
      expect(find.text(mioThermalSensorNote('vendor-5')), findsOneWidget);
      final sensor = find.byKey(const ValueKey('thermal-note-sensor:内核:5'));
      expect(
        find.descendant(of: sensor, matching: find.text('34.0 °C')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sensor, matching: find.text('45.0 °C')),
        findsNothing,
      );

      bridge.emit('frame', {
        'ts': 4,
        'thermalAll': updatedZones.where((zone) => zone['id'] != 5).toList(),
      });
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(thermalSensorOrder(tester), [
        '内核:6',
        '内核:7',
        '内核:0',
        '内核:2',
        '内核:3',
        '内核:4',
      ]);
      expect(sensor, findsNothing);
      expect(find.text(mioThermalSensorNote('vendor-5')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cooling notes explain a missing maximum without inventing one', (
    tester,
  ) async {
    await openThermal(tester, {
      'cooling': [
        {'name': 'vendor-control', 'cur': 2},
      ],
    });
    final disclosure = find.text('冷却设备 · 1 项状态非零');
    await tester.ensureVisible(disclosure);
    await tester.tap(disclosure);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    final explanation = mioCoolingStateNote(false);
    expect(find.text(explanation), findsNothing);
    await tapThermalDetail(tester, 'thermal-note-cooling:vendor-control');
    expect(find.text(explanation), findsOneWidget);
    expect(find.text(mioCoolingStateNote(true)), findsNothing);
    expect(find.textContaining('%'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'missing data shows one useful empty state without empty status panels',
    (tester) async {
      await openThermal(tester, {'battery': <String, dynamic>{}});
      expect(find.text('当前未提供可读取的温度数据'), findsOneWidget);
      expect(find.text('系统温控'), findsNothing);
      expect(find.text('温度传感器'), findsNothing);
      expect(find.text('0.0'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
