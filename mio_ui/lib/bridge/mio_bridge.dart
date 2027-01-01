import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Recursively converts platform-channel maps (`Map<Object?, Object?>`) into
/// Dart `Map<String, dynamic>` trees safe for property access.
dynamic deepConvert(dynamic v) {
  if (v is Map) {
    return v.map((k, val) => MapEntry(k.toString(), deepConvert(val)));
  }
  if (v is List) {
    return v.map<dynamic>(deepConvert).toList(growable: false);
  }
  return v;
}

Map<String, dynamic> asMap(dynamic v) {
  final c = deepConvert(v);
  if (c is Map<String, dynamic>) return c;
  if (c is Map) return c.map((k, val) => MapEntry(k.toString(), val));
  return <String, dynamic>{};
}

Map<String, dynamic>? asMapOrNull(dynamic v) => v == null ? null : asMap(v);

List<dynamic> asList(dynamic v) {
  if (v is List) return v;
  return const <dynamic>[];
}

double? asDouble(dynamic v) {
  final value = v is num ? v.toDouble() : double.tryParse('$v');
  return value != null && value.isFinite ? value : null;
}
int? asInt(dynamic v) => v is num
    ? (v.isFinite ? v.toInt() : null)
    : int.tryParse('$v');
bool asBool(dynamic v, [bool fallback = false]) =>
    v is bool ? v : (v == null ? fallback : '$v' == 'true');

abstract interface class MioBridge {
  bool get isDemo;
  Stream<Map<String, dynamic>> get events;
  Future<void> startListening();
  Future<dynamic> call(String method, [dynamic args]);
  Future<void> dispose();
}

class MioNativeBridge implements MioBridge {
  MioNativeBridge._() : this.testing(demo: kIsWeb || !Platform.isAndroid);

  /// Injectable channels exercise Android failure paths in host tests.
  MioNativeBridge.testing({
    bool demo = false,
    MethodChannel? methods,
    EventChannel? eventChannel,
  }) : isDemo = demo,
       _mc = methods ?? const MethodChannel('com.a41probe.monitor/native'),
       _ec = eventChannel ?? const EventChannel('com.a41probe.monitor/events');

  static final MioNativeBridge instance = MioNativeBridge._();

  final MethodChannel _mc;
  final EventChannel _ec;
  final MioDemoEngine _demo = MioDemoEngine();
  @override
  final bool isDemo;
  bool _probed = false;
  bool? _failed;
  int _generation = 0;

  StreamSubscription<dynamic>? _nativeSub;
  final StreamController<Map<String, dynamic>> _out =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get events => _out.stream;

  void _connection(bool connected) {
    if (_failed == !connected) return;
    _failed = !connected;
    _out.add({'type': 'bridge', 'data': {
      'connected': connected,
      'message': connected ? '' : '原生连接中断，显示最后一次采样，请重试连接',
    }});
  }

  Future<void> startListening() async {
    if (_probed) return;
    _probed = true;
    _failed = null;
    final generation = ++_generation;
    if (!isDemo) {
      try {
        await _nativeSub?.cancel();
        if (generation != _generation) return;
        _nativeSub = _ec.receiveBroadcastStream().listen((raw) {
          if (generation != _generation) return;
          final map = asMap(raw);
          final type = map['type'] as String?;
          final data = map['data'];
          if (type != null && data != null) {
            if (type == 'frame') _connection(true);
            _out.add({'type': type, 'data': deepConvert(data)});
          }
        }, onError: (_) {
          if (generation != _generation) return;
          _probed = false;
          _connection(false);
        });
      } catch (_) {
        _probed = false;
        _connection(false);
      }
    } else {
      _demo.start(_out);
    }
  }

  Future<dynamic> call(String method, [dynamic args]) async {
    final generation = _generation;
    if (!isDemo) {
      try {
        final pending = _mc.invokeMethod<dynamic>(method, args);
        final res = await (method == 'exportCsv' ? pending :
            pending.timeout(const Duration(seconds: 25)));
        return deepConvert(res);
      } on MissingPluginException {
        if (generation == _generation) _connection(false);
        throw StateError('原生功能不可用，请重试连接');
      } on TimeoutException {
        if (generation == _generation) _connection(false);
        rethrow;
      } on PlatformException catch (e) {
        throw Exception(e.message ?? e.code);
      }
    }
    return _demo.handle(method, args);
  }

  Future<void> dispose() async {
    ++_generation;
    _probed = false;
    final old = _nativeSub;
    _nativeSub = null;
    _demo.stop();
    await old?.cancel();
    // The bridge is a process-wide singleton: keep `_out` open and allow a
    // fresh store to re-attach instead of permanently closing the stream.
  }
}

/// High-fidelity live simulator used for web and non-Android previews, so
/// prism_ui animations and data views can be
/// exercised interactively with realistic telemetry.
class MioDemoEngine {
  final math.Random _rng = math.Random(2027);
  Timer? _timer;
  final Set<Timer> _timers = <Timer>{};
  StreamController<Map<String, dynamic>>? _sink;
  double _phase = 0;

  final Map<String, dynamic> prefs = <String, dynamic>{
    'themeMode': 'system',
    'seedColor': 0xFF2B6CB0.toInt(),
    'colorStyle': 'soft',
    'pureBlack': false,
    'glassQuality': 'ultra',
    'floatingBar': true,
    'tabAnimation': 'slide',
    'reduceMotion': false,
    'showArtwork': true,
    'artworkSize': 'medium',
    'customTextScale': false,
    'textScale': 1.0,
    'onboardDone': true,
    'sidebarExpanded': false,
  };

  late final List<double> cpuHist = List<double>.filled(60, 34, growable: true);
  late final List<double> gpuBusyHist = List<double>.filled(60, 18, growable: true);
  late final List<double> powerHist = List<double>.filled(60, 5.2, growable: true);
  late final List<double> curHist = List<double>.filled(60, -1.2, growable: true);
  late final List<double> voltHist = List<double>.filled(60, 4.15, growable: true);
  late final List<double> tempHist = List<double>.filled(60, 38.0, growable: true);
  late final List<double> gpuTempHist = List<double>.filled(60, 36.5, growable: true);
  late final List<List<double>> freqHist = List<List<double>>.generate(
    8,
    (i) => List<double>.filled(60, i < 2 ? 3200 : (i < 6 ? 2400 : 1600), growable: true),
  );

  double soc = 72;
  bool charging = true;
  bool sensorsActive = false;
  int revision = 0;
  bool agentRunning = false;
  int agentStartedAt = 0;
  bool agentKeepAwake = true;
  bool batteryWhitelisted = true;
  bool notificationGranted = true;

  final Map<String, dynamic> remote = <String, dynamic>{
    'scanning': false,
    'autoConnect': true,
    'autoReconnect': true,
    'devices': <dynamic>[],
  };

  MioDemoEngine() {
        remote['devices'] = <dynamic>[
      _makeDemoRemote(
        key: 'demo-pad',
        host: '192.168.31.108',
        port: 45810,
        name: 'Z40S 平板',
        model: 'NX729J',
        state: 'ONLINE',
        latency: 6,
      ),
      _makeDemoRemote(
        key: 'demo-phone',
        host: '192.168.31.142',
        port: 45810,
        name: '卧室备用机',
        model: '2304FPN6DC',
        state: 'OFFLINE',
        latency: null,
      ),
    ];
  }

  Map<String, dynamic> _makeDemoRemote({
    required String key,
    required String host,
    required int port,
    required String name,
    required String model,
    required String state,
    required int? latency,
  }) {
    final online = state == 'ONLINE';
    return <String, dynamic>{
      'key': key,
      'host': host,
      'port': port,
      'serviceName': name,
      'state': state,
      'latencyMs': latency,
      'source': 'DEMO',
      'log': online ? '已连接 · 1s 推送' : '连接已断开',
      'info': <String, dynamic>{
        'name': name,
        'brand': 'nubia / Xiaomi',
        'model': model,
        'device': 'demo',
        'manufacturer': 'Demo',
        'android': '16',
        'sdk': 36,
        'kernel': '6.6.30-android15',
        'soc': 'SM8650',
        'appVer': '2.0.0',
        'priv': online ? 'shizuku' : 'free',
        'privLabel': online ? 'Shizuku' : '免提权',
        'platform': 'pineapple',
        'socName': '骁龙 8 Gen 3',
      },
      'snap': online
          ? <String, dynamic>{
              'ts': DateTime.now().millisecondsSinceEpoch,
              'priv': 'shizuku',
              'privLabel': 'Shizuku',
              'cpuTotal': 41.5,
              'coreBusy': List<double>.generate(8, (i) => 30.0 + i * 5),
              'freqs': [2100, 2150, 2200, 2250, 1850, 1900, 1800, 1750],
              'maxFreqs': [3187, 3187, 2956, 2956, 2752, 2752, 2707, 2707],
              'clusters': ['0-3', '0-3', '0-3', '0-3', '4-6', '4-6', '4-6', '7'],
              'governor': 'schedutil',
              'gpuBusy': 23.0,
              'gpuFreq': 680,
              'gpuTemp': 39.2,
              'thermalStatus': 0,
              'hal': <dynamic>[
                {'name': 'soc', 'type': 'soc', 'tempC': 42.1},
                {'name': 'battery', 'type': 'battery', 'tempC': 33.4},
                {'name': 'skin', 'type': 'skin', 'tempC': 35.0},
              ],
              'cooling': <dynamic>[
                {'name': 'thermal-pmic', 'cur': 0, 'max': 5, 'active': false},
              ],
              'battery': <String, dynamic>{
                'capacity': 64,
                'voltage': 3.94,
                'currentA': -0.62,
                'powerW': -2.44,
                'tempC': 33.4,
                'status': 'Discharging',
                'healthPercent': 95,
                'cycle': 412,
                'tech': 'Li-ion',
                'chargeMode': '未充电',
                'inputVoltV': null,
                'inputCurA': null,
                'inputPowerW': null,
              },
              'mem': <String, dynamic>{
                'totalGB': 15.58,
                'availGB': 6.42,
                'usedPercent': 58.8,
                'swapUsedGB': 1.2,
                'swapTotalGB': 8.0,
              },
            }
          : null,
    };
  }

  void start(StreamController<Map<String, dynamic>> out) {
    _sink = out;
    _emitAll();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _tick();
      out.add({'type': 'frame', 'data': frameMap()});
      if (agentRunning) {
        out.add({'type': 'agent', 'data': agentMap()});
      }
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  /// Schedules a one-shot demo timer that is cancelled on stop() and never
  /// fires after the demo engine was torn down.
  void _later(Duration d, void Function() fn) {
    late final Timer t;
    t = Timer(d, () {
      _timers.remove(t);
      if (_timer == null) return; // stopped
      fn();
    });
    _timers.add(t);
  }

  void _emitAll() {
    final s = _sink;
    if (s == null || s.isClosed) return;
    s.add({'type': 'frame', 'data': frameMap()});
    s.add({'type': 'prefs', 'data': Map<String, dynamic>.from(prefs)});
    s.add({'type': 'remote', 'data': remote});
    s.add({'type': 'agent', 'data': agentMap()});
  }

  double _wave(double amp, double base, double speed, [int salt = 0]) {
    _phase += 0.0004 * speed;
    return base +
        math.sin(_phase * 3 + salt) * amp +
        (_rng.nextDouble() - 0.5) * amp * 0.9;
  }

  void _push(List<double> list, double v, [double min = 0]) {
    final nv = math.max(min, v);
    if (list.isEmpty) {
      list.add(nv);
      return;
    }
    // Safe shift for both growable and fixed-length buffers
    for (int i = 0; i < list.length - 1; i++) {
      list[i] = list[i + 1];
    }
    list[list.length - 1] = nv;
  }

  void _tick() {
    revision++;
    final baseCpu = _wave(14, 36, 1.2);
    _push(cpuHist, baseCpu);
    _push(gpuBusyHist, _wave(12, 24, 0.9, 2));
    final p = charging ? math.max(2.0, _wave(6, 16, 1.4, 4)) : _wave(3, 4.2, 1.1, 5);
    _push(powerHist, p, -30);
    _push(curHist, p / 4.05, -10);
    _push(voltHist, 4.02 + (p > 0 ? 0.14 : 0.0) + _wave(0.015, 0, 2), 3.5);
    final temp = _wave(1.4, 39.5 + baseCpu * 0.12, 0.5, 7);
    _push(tempHist, temp, 20);
    _push(gpuTempHist, temp - 2.2, 20);
    if (charging) soc = math.min(100, soc + 0.008);
    for (int i = 0; i < 8; i++) {
      final baseF = i < 2 ? 2950 + baseCpu * 18 : (i < 6 ? 2150 + baseCpu * 11 : 1350 + baseCpu * 6);
      final row = freqHist[i];
      row.add(math.max(600, baseF + _wave(240, 0, 2, i)));
      if (row.length > 60) row.removeAt(0);
    }
    // Update first online demo remote slightly
    final devs = remote['devices'] as List<dynamic>;
    if (devs.isNotEmpty) {
      final first = devs.first as Map<String, dynamic>;
      final snap = first['snap'] as Map<String, dynamic>?;
      if (snap != null) {
        snap['cpuTotal'] = (baseCpu * 0.8).toDouble();
        snap['gpuBusy'] = math.max(5.0, gpuBusyHist.last * 0.7).toDouble();
        final lat = (5 + _rng.nextInt(4)).toDouble();
        first['latencyMs'] = lat;
      }
    }
  }

  Map<String, dynamic> frameMap() {
    final cpu = cpuHist.last.clamp(0, 100);
    final memUsed = (52 + math.sin(_phase * 4) * 3).clamp(10, 95);
    final zones = <Map<String, dynamic>>[
      for (int i = 0; i < 8; i++)
        _zone('cpu-$i-0', 'CPU 核心 $i', (tempHist.last - 1.5 + (i % 3) + (i < 2 ? 2.5 : 0))),
      _zone('gpu-0', 'GPU 结温', gpuTempHist.last),
      _zone('soc-therm', 'SoC 封装', tempHist.last - 0.8),
      _zone('skin-therm', '外壳表面', tempHist.last - 6.5),
      _zone('battery', '电池电芯', tempHist.last - 5.2),
      _zone('pm8350-skin', '电源管理 IC', tempHist.last - 2.1),
      _zone('modem-0', '基带 Modem', tempHist.last - 3.4),
      _zone('ddr-0', '内存 LPDDR5X', tempHist.last - 3.8),
    ];
    final maxZ = zones.reduce((a, b) => (asDouble(a['tempC']) ?? 0) > (asDouble(b['tempC']) ?? 0) ? a : b);
    final avg = zones.map((z) => asDouble(z['tempC']) ?? 0).reduce((a, b) => a + b) / zones.length;

    return <String, dynamic>{
      'ts': DateTime.now().millisecondsSinceEpoch,
      'sampleMs': 18,
      'loadStr': '1.42 1.18 0.96 2/1450 2184',
      'memTotalMB': 15940,
      'governor': 'schedutil / walt',
      'thermalStatus': 0,
      'cpuTotalPercent': double.parse(cpu.toStringAsFixed(1)),
      'corePercent': List<double>.generate(8, (i) => (math.max(2.0, cpu + (i < 2 ? 12 : (i > 5 ? -14 : 0)) + _wave(5, 0, 2, i))).clamp(0.0, 100.0).toDouble()),
      'shizukuActive': false,
      'shizukuServiceUp': true,
      'shizukuAuthorized': false,
      'rootAvailable': false,
      'isStale': false,
      'lastSuccessAt': DateTime.now().millisecondsSinceEpoch,
      'battery': <String, dynamic>{
        'capacity': soc.round(),
        'voltage': voltHist.last,
        'currentA': curHist.last,
        'powerW': powerHist.last,
        'tempC': double.parse((tempHist.last - 5.2).toStringAsFixed(1)),
        'tempBmC': double.parse((tempHist.last - 5.5).toStringAsFixed(1)),
        'chargeFull': 5680,
        'chargeDesign': 6000,
        'cycleCount': 286,
        'health': 'Good',
        'status': charging ? 'Charging' : 'Discharging',
        'tech': 'Li-ion Si-C',
        'chargeType': charging ? 'PD PPS' : null,
        'inputVoltV': charging ? 9.12 : null,
        'inputCurA': charging ? 2.36 : null,
        'voltageMaxV': 4.48,
        'chargeCounterUah': 4326000,
        'chargeControlLimit': 4,
        'chargeControlLimitMax': 5,
        'maxChargingCurrentUa': 8000000,
        'maxChargingVoltageUv': 15000000,
        'ueventUsed': true,
        'state': charging ? 'CHARGING' : 'DISCHARGING',
        'healthPercent': 94.7,
        'isCharging': charging,
        'isFull': false,
        'isPlugged': charging,
        'currentDisplay': curHist.last,
        'powerDisplay': powerHist.last,
        'powerCalcW': voltHist.last * curHist.last,
        'powerShown': powerHist.last,
        'inputPowerW': charging ? 18.4 : null,
        'effectiveInputPowerW': charging ? 18.4 : null,
        'uiPowerW': powerHist.last,
        'chargeMode': charging ? 'PD PPS · 9V 档位' : '未接充电器',
      },
      'cores': List<Map<String, dynamic>>.generate(8, (i) {
        final maxM = i < 2 ? 4320 : (i < 6 ? 3260 : 2430);
        final f = freqHist[i].last;
        return <String, dynamic>{
          'index': i,
          'cluster': i < 2 ? 2 : (i < 6 ? 1 : 0),
          'clusterLabel': i < 2 ? '超大核 · Cortex-X4' : (i < 6 ? '性能核 · A720' : '能效核 · A520'),
          'freqMHz': double.parse(f.toStringAsFixed(0)),
          'maxMHz': maxM,
          'freqKHz': (f * 1000).toInt(),
          'maxKHz': maxM * 1000,
          'colorRole': i < 2 ? 'tertiary' : (i < 6 ? 'primary' : 'secondary'),
        };
      }),
      'gpu': <String, dynamic>{
        'busyPercent': double.parse(gpuBusyHist.last.clamp(0, 100).toStringAsFixed(1)),
        'freqMHz': 315 + (gpuBusyHist.last * 5.5),
        'freqState': 'OK',
        'temp0C': gpuTempHist.last,
        'temp1C': gpuTempHist.last - 0.4,
        'tempState': 'OK',
        'freqRaw': 0,
        'freqNode': '/sys/class/kgsl/kgsl-3d0/devfreq/cur_freq',
      },
      'mem': <String, dynamic>{
        'totalKB': 16322560,
        'freeKB': (16322560 * (1 - memUsed / 100)).round(),
        'availKB': (16322560 * (1 - (memUsed - 14) / 100)).round(),
        'cachedKB': 3820000,
        'swapTotalKB': 8388608,
        'swapFreeKB': 6120000,
        'totalGB': 15.56,
        'availGB': double.parse((15.56 * (1 - (memUsed - 14) / 100)).toStringAsFixed(2)),
        'usedPercent': double.parse(memUsed.toStringAsFixed(1)),
        'swapUsedPercent': 27.1,
        'swapUsedGB': 2.17,
        'swapTotalGB': 8.0,
      },
      'thermalAll': zones,
      'thermalTop': (List<Map<String, dynamic>>.from(zones)..sort((a, b) => (asDouble(b['tempC']) ?? 0).compareTo(asDouble(a['tempC']) ?? 0))).take(8).toList(),
      'cooling': <Map<String, dynamic>>[
        {'id': 0, 'name': 'cpufreq-cpu0', 'cur': 0, 'max': 10, 'active': false, 'ratio': 0.0},
        {'id': 1, 'name': 'cpufreq-cpu6', 'cur': 1, 'max': 12, 'active': true, 'ratio': 0.083},
        {'id': 2, 'name': 'devfreq-gpu', 'cur': 0, 'max': 8, 'active': false, 'ratio': 0.0},
      ],
      'halTemps': <Map<String, dynamic>>[
        {'name': 'soc', 'type': 'soc', 'typeLabel': 'SoC', 'tempC': double.parse((tempHist.last + 0.6).toStringAsFixed(1))},
        {'name': 'battery', 'type': 'battery', 'typeLabel': '电池', 'tempC': double.parse((tempHist.last - 5.2).toStringAsFixed(1))},
        {'name': 'skin', 'type': 'skin', 'typeLabel': '外壳', 'tempC': double.parse((tempHist.last - 6.5).toStringAsFixed(1))},
        {'name': 'cpu', 'type': 'cpu', 'typeLabel': 'CPU', 'tempC': double.parse((tempHist.last + 1.2).toStringAsFixed(1))},
        {'name': 'gpu', 'type': 'gpu', 'typeLabel': 'GPU', 'tempC': double.parse(gpuTempHist.last.toStringAsFixed(1))},
      ],
      'thresholds': <Map<String, dynamic>>[
        {'name': 'cpu-throttle', 'type': 'cpu', 'throttleC': 95.0, 'shutdownC': 115.0},
        {'name': 'skin-throttle', 'type': 'skin', 'throttleC': 44.0, 'shutdownC': 50.0},
        {'name': 'battery-throttle', 'type': 'battery', 'throttleC': 45.0, 'shutdownC': 55.0},
      ],
      'maxThermal': maxZ,
      'thermalAvg': double.parse(avg.toStringAsFixed(1)),
      'shellMax': <String, dynamic>{'name': 'skin-therm', 'tempC': double.parse((tempHist.last - 6.5).toStringAsFixed(1))},
      'hist': <String, dynamic>{
        'cpuTotal': List<double>.from(cpuHist),
        'freq': freqHist.map(List<double>.from).toList(),
        'gpuBusy': List<double>.from(gpuBusyHist),
        'volt': List<double>.from(voltHist),
        'cur': List<double>.from(curHist),
        'power': List<double>.from(powerHist),
        'temp': List<double>.from(tempHist),
        'gpuTemp': List<double>.from(gpuTempHist),
      },
      'liveSensors': sensorsActive
          ? <String, dynamic>{
              '1': [0.12 + _wave(0.05, 0, 3), -0.18 + _wave(0.05, 0, 3, 1), 9.76 + _wave(0.04, 0, 3, 2)],
              '4': [0.02 + _wave(0.02, 0, 2), -0.04 + _wave(0.02, 0, 2, 1), 0.01],
              '5': [65.0],
              '6': [0.4, -9.81, 0.2],
              '8': [0.2, 0.05, -0.1],
              '2': [-0.4 + _wave(0.1, 0, 1), 21.3, 0.02],
            }
          : <String, dynamic>{},
      'cap24': <Map<String, dynamic>>[
        for (int h = 23; h >= 0; h--)
          <String, dynamic>{
            'ts': DateTime.now().millisecondsSinceEpoch - h * 3600000,
            'cap': (soc - h * 1.1 + 22).clamp(20, 100).toDouble(),
          },
      ],
    };
  }

  Map<String, dynamic> _zone(String id, String name, double t) => <String, dynamic>{
        'id': id,
        'name': name,
        'tempC': double.parse(t.toStringAsFixed(1)),
        'tempSafe': t < 70,
        'tempMC': (t * 1000).round(),
        'state': 'OK',
        'priv': 'FREE',
      };

  List<Map<String, dynamic>> sensorsList() => <Map<String, dynamic>>[
        _sensor(1, 'ICM456XY Accelerometer', 'android.sensor.accelerometer', 'TDK Invensense', 1.0, 156.96, 0.01, 0.24, false),
        _sensor(2, 'TMD3719 Ambient Light', 'android.sensor.light', 'ams AG', 1.0, 65535.0, 1.0, 0.35, true),
        _sensor(4, 'ICM456XY Gyroscope', 'android.sensor.gyroscope', 'TDK Invensense', 1.0, 34.9, 0.001, 0.55, false),
        _sensor(5, 'BMP581 Barometer', 'android.sensor.pressure', 'Bosch', 1.0, 1100.0, 0.01, 0.12, false),
        _sensor(6, 'ICM456XY Linear Acceleration', 'android.sensor.linear_acceleration', 'TDK Invensense', 1.0, 156.96, 0.01, 0.24, false),
        _sensor(8, 'BMI270 Gravity', 'android.sensor.gravity', 'Bosch', 1.0, 19.6, 0.01, 0.24, false),
        _sensor(2 + 3, 'MMC56X3X Magnetometer', 'android.sensor.magnetic_field', 'MEMSIC', 1.0, 4912.0, 0.1, 0.2, false),
        _sensor(10, 'Step Counter', 'android.sensor.step_counter', 'Qualcomm', 1.0, 1e9, 1.0, 0.002, true),
        _sensor(13, 'SHT45 Ambient Temperature', 'android.sensor.ambient_temperature', 'Sensirion', 1.0, 125.0, 0.01, 0.05, false),
      ];

  Map<String, dynamic> _sensor(int type, String name, String st, String vendor, double res, double maxR, double power, double minDelay, bool wake) =>
      <String, dynamic>{
        'type': type,
        'name': name,
        'stringType': st,
        'vendor': vendor,
        'version': 1,
        'resolution': res,
        'maxRange': maxR,
        'power': power,
        'minDelay': (minDelay * 1000).round(),
        'wakeUp': wake,
        'values': null,
      };

  Map<String, dynamic> agentMap() => <String, dynamic>{
        'running': agentRunning,
        'port': 45810,
        'startedAt': agentStartedAt,
        'priv': 'FREE',
        'privLabel': '普通模式',
        'clients': agentRunning
            ? [
                {'host': '192.168.31.66', 'connectedAt': DateTime.now().millisecondsSinceEpoch - 42000},
              ]
            : <dynamic>[],
        'info': <String, dynamic>{
          'name': '演示设备',
          'brand': 'Mio',
          'model': 'PRTS-Preview',
          'soc': 'SM8650',
          'socName': '骁龙 8 Gen 3',
          'priv': 'FREE',
          'privLabel': '普通模式',
        },
      };

  Future<dynamic> handle(String method, dynamic args) async {
    switch (method) {
      case 'getBootstrap':
        return <String, dynamic>{
          'device': <String, dynamic>{
            'manufacturer': 'Mio Lab (演示)',
            'brand': 'Mio',
            'model': 'PRTS-Preview-8G3',
            'device': 'mio_demo',
            'product': 'mio_demo',
            'android': '16',
            'sdk': 36,
            'securityPatch': '2026-12-05',
            'abi': 'arm64-v8a',
            'soc': 'SM8650',
            'socName': '骁龙 8 Gen 3',
            'platform': 'pineapple',
            'kernel': '6.6.30-android15-gdemob64',
            'mem': '16 GB LPDDR5X',
            'storage': '512 GB UFS 4.0',
            'screen': '1440 × 3200 · 6.78"',
            'refreshRate': '144 Hz',
            'appVersion': '2.0.0 (演示)',
          },
          'prefs': Map<String, dynamic>.from(prefs),
          'frame': frameMap(),
          'remote': remote,
          'agent': agentMap(),
          'batteryWhitelisted': batteryWhitelisted,
          'notificationGranted': notificationGranted,
          'keepAlive': [
            {'id': 'battery', 'title': '电池优化白名单', 'sub': '忽略电池优化以保持后台持续采样', 'button': '前往'},
            {'id': 'autostart', 'title': '自启动与后台运行', 'sub': '允许应用自启动、关联启动与后台高耗电', 'button': '设置'},
            {'id': 'recent', 'title': '最近任务卡片加锁', 'sub': '在最近任务界面下拉或长按 Mio 卡片加锁', 'button': '了解'},
          ],
          'recentLockTip': '打开最近任务卡片，下拉或长按 Mio 卡片选择「锁定」，防止一键清理后台。',
        };
      case 'getSnapshot':
      case 'quickRefresh':
        return frameMap();
      case 'forceRefresh':
      case 'refreshShizuku':
      case 'requestShizukuPermission':
        await Future<void>.delayed(const Duration(milliseconds: 450));
        _emitAll();
        return true;
      case 'oneClickAuth':
        await Future<void>.delayed(const Duration(milliseconds: 600));
        return '演示模式未连接 Android 原生桥：在真机上此处会自动尝试 Root 或 Shizuku 授权';
      case 'setPreference':
        final m = asMap(args);
        final k = m['key']?.toString() ?? '';
        final v = m['value'];
        prefs[k] = v is int && k == 'seedColor' ? v : (v is num ? v.toDouble() : v);
        if (k == 'seedColor' && v is int) prefs[k] = v;
        _emitAll();
        return Map<String, dynamic>.from(prefs);
      case 'setSensorsActive':
        sensorsActive = args == true;
        return true;
      case 'getSensorsList':
        return sensorsList();
      case 'exportCsv':
        await Future<void>.delayed(const Duration(milliseconds: 500));
        return 'CSV 已导出到「下载/Mio」目录（演示提示：共写入 1 帧完整 META/RAW/RENDERED 数据）';
      case 'requestBatteryWhitelist':
      case 'isBatteryWhitelisted':
        batteryWhitelisted = true;
        return true;
      case 'launchShizuku':
        return '演示模式无法启动 Shizuku 应用';
      case 'openUrl':
        return true;
      case 'startMonitorScan':
        remote['scanning'] = true;
        _emitAll();
        _later(const Duration(seconds: 3), () {
          remote['scanning'] = false;
          _emitAll();
        });
        return remote;
      case 'stopMonitorScan':
        remote['scanning'] = false;
        _emitAll();
        return remote;
      case 'setMonitorAutoConnect':
        remote['autoConnect'] = args == true;
        _emitAll();
        return remote;
      case 'setMonitorAutoReconnect':
        remote['autoReconnect'] = args == true;
        _emitAll();
        return remote;
      case 'manualAddDevice':
        final m = asMap(args);
        final host = m['host']?.toString() ?? '192.168.31.200';
        final port = asInt(m['port']) ?? 45810;
        final dev = _makeDemoRemote(
          key: 'manual-$host:$port',
          host: host,
          port: port,
          name: '手动添加设备',
          model: 'Remote',
          state: 'ONLINE',
          latency: 12,
        );
        (remote['devices'] as List<dynamic>).insert(0, dev);
        _emitAll();
        return 'manual-$host:$port';
      case 'removeDevice':
        final k = args.toString();
        (remote['devices'] as List<dynamic>).removeWhere((d) => asMap(d)['key'] == k);
        _emitAll();
        return true;
      case 'connectDevice':
        final k = args.toString();
        for (final d in (remote['devices'] as List<dynamic>)) {
          final dm = d as Map<String, dynamic>;
          if (dm['key'] == k) {
            dm['state'] = 'CONNECTING';
          }
        }
        _emitAll();
        _later(const Duration(milliseconds: 900), () {
          for (final d in (remote['devices'] as List<dynamic>)) {
            final dm = d as Map<String, dynamic>;
            if (dm['key'] == k) {
              dm['state'] = 'ONLINE';
              dm['latencyMs'] = 8;
              dm['snap'] = _makeDemoRemote(
                key: k,
                host: dm['host'].toString(),
                port: asInt(dm['port']) ?? 45810,
                name: dm['serviceName']?.toString() ?? '设备',
                model: (dm['info'] as Map<String, dynamic>?)?['model']?.toString() ?? 'Model',
                state: 'ONLINE',
                latency: 8,
              )['snap'];
            }
          }
          _emitAll();
        });
        return true;
      case 'startAgent':
        agentRunning = true;
        agentStartedAt = DateTime.now().millisecondsSinceEpoch;
        _emitAll();
        return '被监控服务已启动（演示）· 端口 45810';
      case 'stopAgent':
        agentRunning = false;
        _emitAll();
        return '被监控服务已停止（演示）';
      case 'setAgentKeepAwake':
        agentKeepAwake = args == true;
        return true;
      case 'getAgentPrefs':
        return <String, dynamic>{
          'keepAwake': agentKeepAwake,
          'batteryWhitelisted': batteryWhitelisted,
          'notificationGranted': notificationGranted,
        };
      case 'getTimeInState':
        final core = (args as num?)?.toInt() ?? 0;
        final peaks = <int, int>{0: 1400, 1: 1800, 2: 2200, 3: 2600};
        final peak = peaks[core % 4] ?? 1800;
        final steps = <int>[800, 1100, 1400, 1700, 2000, 2300, 2600, 2900, 3200];
        return <Map<String, dynamic>>[
          for (final f in steps)
            <String, dynamic>{
              'freqMHz': f,
              'ratio': math.exp(-math.pow(f - peak, 2) / 320000) * 0.42 + 0.02,
            },
        ];
      default:
        return null;
    }
  }
}

String prettyJson(dynamic v) {
  const encoder = JsonEncoder.withIndent('  ');
  return encoder.convert(deepConvert(v));
}
