import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/bridge/mio_bridge.dart';
import 'package:mio_ui/state/mio_store.dart';

void main() {
  group('Bridge value coercion & deepConvert', () {
    test('deepConvert converts nested platform maps to Map<String, dynamic>', () {
      final raw = <Object?, Object?>{
        'cores': <Object?>[
          <Object?, Object?>{'index': 0, 'freqMHz': 1800},
          <Object?, Object?>{'index': 1, 'freqMHz': 2400},
        ],
        'battery': <Object?, Object?>{'capacity': 87, 'tempC': 32.5},
      };
      final out = deepConvert(raw);
      expect(out, isA<Map<String, dynamic>>());
      final m = asMap(out);
      final cores = asList(m['cores']);
      expect(cores.length, 2);
      expect(asMap(cores[1])['freqMHz'], 2400);
    });

    test('asDouble / asInt / asBool handle null and string/num inputs safely', () {
      expect(asDouble('42.5'), 42.5);
      expect(asDouble(12), 12.0);
      expect(asDouble('bad'), isNull);
      expect(asDouble(null), isNull);
      expect(asInt('42'), 42);
      expect(asInt(3.9), 3);
      expect(asInt(null), isNull);
      expect(asBool('true'), isTrue);
      expect(asBool(1), isFalse); // Strict contract: only bool true or string 'true'
      expect(asBool(true), isTrue);
      expect(asBool(null), isFalse);
      expect(asBool(null, true), isTrue);
    });

    test('asMap and asMapOrNull handle non-map inputs without throwing', () {
      expect(asMap(null), isEmpty);
      expect(asMap('nope'), isEmpty);
      expect(asMapOrNull(null), isNull);
      expect(asMapOrNull(<String, dynamic>{'a': 1}), <String, dynamic>{'a': 1});
    });
  });

  group('MioStore data mapping contract', () {
    test('defaults align with FlClash / Mio bridge defaults', () {
      final store = MioStore();
      expect(store.seedColorRaw, 0xFF2B6CB0);
      expect(store.themeMode, 'system');
      expect(store.glassQuality, 'ultra');
      expect(store.floatingBar, isTrue);
      expect(store.tabAnimation, 'slide');
      expect(store.textScale, 1.0);
      store.dispose();
    });

    test('seedColorRaw masks signed 32-bit integers to unsigned ARGB', () {
      final store = MioStore();
      store.prefs['seedColor'] = -1;
      expect(store.seedColorRaw, 0xFFFFFFFF);
      store.prefs['seedColor'] = -13931344;
      expect(store.seedColorRaw, 0xFF2B6CB0);
      store.dispose();
    });

    test('textScale clamps to [0.8, 1.4]', () {
      final store = MioStore();
      store.prefs['textScale'] = 2.5;
      expect(store.textScale, 1.4);
      store.prefs['textScale'] = 0.2;
      expect(store.textScale, 0.8);
      store.prefs['textScale'] = 1.15;
      expect(store.textScale, 1.15);
      store.dispose();
    });

    test('maxThermalC / maxThermalName read thermal zone map and fall back', () {
      final store = MioStore();
      store.frame = <String, dynamic>{
        'maxThermal': <String, dynamic>{'name': 'cpu-0-1', 'tempC': 67.4},
        'thermalAll': <dynamic>[
          <String, dynamic>{'name': 'gpu-0', 'tempC': 58.0},
          <String, dynamic>{'name': 'cpu-0-1', 'tempC': 67.4},
        ],
        'corePercent': <dynamic>[23.5, 41.0, null],
        'shellMax': <String, dynamic>{'name': 'skin', 'tempC': 38.2},
        'shizukuAuthorized': true,
        'shizukuActive': true,
        'rootAvailable': false,
      };
      expect(store.maxThermalC, closeTo(67.4, 1e-6));
      expect(store.maxThermalName, 'cpu-0-1');
      expect(store.corePercentAt(0), closeTo(23.5, 1e-6));
      expect(store.corePercentAt(2), isNull);
      expect(store.corePercentAt(99), isNull);
      expect(store.shellMax?['name'], 'skin');
      expect(store.privTag, 'SHIZUKU');
      store.frame['rootAvailable'] = true;
      expect(store.privTag, 'ROOT');
      store.dispose();
    });
  });
}
