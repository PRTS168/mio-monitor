import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Color;
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../ui/mio_fonts.dart';

/// Single source of truth for telemetry frames, preferences, remote devices
/// and the local monitoring agent, bridged to Kotlin over Method/EventChannel.
class MioStore extends ChangeNotifier {
  MioStore() : _bridge = MioNativeBridge.instance;

  final MioNativeBridge _bridge;
  StreamSubscription<Map<String, dynamic>>? _sub;

  bool ready = false;
  bool isDemo = false;
  bool refreshing = false;
  final ValueNotifier<bool> barLoading = ValueNotifier<bool>(false);
  int frameTick = 0;

  Map<String, dynamic> device = <String, dynamic>{};
  Map<String, dynamic> prefs = defaultPrefs();
  Map<String, dynamic> frame = <String, dynamic>{};
  Map<String, dynamic> remote = <String, dynamic>{
    'devices': <dynamic>[],
    'scanning': false,
    'autoConnect': true,
    'autoReconnect': true,
  };
  Map<String, dynamic> agent = <String, dynamic>{};
  List<Map<String, dynamic>> keepAlive = <Map<String, dynamic>>[];
  String recentLockTip = '';
  List<Map<String, dynamic>> sensorsList = <Map<String, dynamic>>[];
  bool batteryWhitelisted = false;
  bool notificationGranted = true;
  bool agentKeepAwake = true;

  final Set<VoidCallback> _frameListeners = <VoidCallback>{};

  static Map<String, dynamic> defaultPrefs() => <String, dynamic>{
        'themeMode': 'system',
        'seedColor': -13931344, // 0xFF2B6CB0 signed 32-bit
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
        'onboardDone': false,
        'sidebarExpanded': false,
        'fontStyle': kMioDefaultFontStyle,
        'hapticFeedback': true,
      };

  Future<void> init() async {
    await _bridge.startListening();
    isDemo = _bridge.isDemo;
    _sub = _bridge.events.listen((event) {
      final type = event['type'];
      final data = event['data'];
      if (type == null || data is! Map) return;
      final map = Map<String, dynamic>.from(asMap(data));
      switch (type) {
        case 'frame':
          frame = map;
          frameTick++;
          notifyListeners();
          for (final cb in _frameListeners.toList()) {
            cb();
          }
          break;
        case 'prefs':
          prefs = <String, dynamic>{...prefs, ...map};
          notifyListeners();
          break;
        case 'remote':
          remote = map;
          notifyListeners();
          break;
        case 'agent':
          agent = map;
          notifyListeners();
          break;
      }
    });
    try {
      final boot = asMap(await _bridge.call('getBootstrap'));
      if (boot.isNotEmpty) {
        device = asMap(boot['device']);
        prefs = <String, dynamic>{...prefs, ...asMap(boot['prefs'])};
        if (asMap(boot['frame']).isNotEmpty) frame = asMap(boot['frame']);
        if (asMap(boot['remote']).isNotEmpty) remote = asMap(boot['remote']);
        if (asMap(boot['agent']).isNotEmpty) agent = asMap(boot['agent']);
        batteryWhitelisted = asBool(boot['batteryWhitelisted'], batteryWhitelisted);
        notificationGranted = asBool(boot['notificationGranted'], true);
        keepAlive = asList(boot['keepAlive']).map(asMap).toList(growable: false);
        recentLockTip = boot['recentLockTip']?.toString() ?? '';
      }
    } catch (_) {
      // Native side might still be warming up; event stream continues.
    }
    isDemo = _bridge.isDemo;
    await refreshAgentPrefs();
    ready = true;
    notifyListeners();
  }

  void addFrameListener(VoidCallback cb) => _frameListeners.add(cb);
  void removeFrameListener(VoidCallback cb) => _frameListeners.remove(cb);

  // ---------------- Preferences helpers ----------------

  String get themeMode => prefs['themeMode']?.toString() ?? 'system';
  int get seedColorRaw => (asInt(prefs['seedColor']) ?? -13931344) & 0xFFFFFFFF;
  String get colorStyle => prefs['colorStyle']?.toString() ?? 'soft';
  bool get pureBlack => asBool(prefs['pureBlack']);
  String get glassQuality {
    final raw = prefs['glassQuality']?.toString() ?? 'ultra';
    return raw == 'off' ? 'ultra' : raw;
  }
  bool get floatingBar => asBool(prefs['floatingBar'], true);
  String get tabAnimation => prefs['tabAnimation']?.toString() ?? 'slide';
  bool get reduceMotion => asBool(prefs['reduceMotion']);
  bool get showArtwork => asBool(prefs['showArtwork'], true);

  /// Reference branch ArtworkSize: off / small(300dp) / medium(420dp) / large(540dp).
  String get artworkSize {
    final v = prefs['artworkSize']?.toString() ?? 'medium';
    if (v == 'off' || v == 'small' || v == 'medium' || v == 'large') return v;
    return showArtwork ? 'medium' : 'off';
  }

  double get artworkHeightDp {
    switch (artworkSize) {
      case 'small':
        return 300;
      case 'medium':
        return 420;
      case 'large':
        return 540;
      default:
        return 0;
    }
  }
  bool get customTextScale => asBool(prefs['customTextScale']);
  double get textScale => (asDouble(prefs['textScale']) ?? 1.0).clamp(0.8, 1.4);
  bool get onboardDone => asBool(prefs['onboardDone']);
  bool get sidebarExpanded => asBool(prefs['sidebarExpanded']);
  String get fontStyle => mioFontStyleId(prefs['fontStyle']?.toString());
  bool get hapticFeedback => asBool(prefs['hapticFeedback'], true);

  Future<void> setPref(String key, dynamic value) async {
    var sendValue = value;
    if (key == 'seedColor' && value is int) {
      sendValue = value.toSigned(32);
    }
    prefs = <String, dynamic>{...prefs, key: key == 'seedColor' ? sendValue : value};
    notifyListeners();
    try {
      final res = await _bridge.call('setPreference', <String, dynamic>{
        'key': key,
        'value': sendValue,
      });
      if (res is Map) {
        prefs = <String, dynamic>{...prefs, ...asMap(res)};
        notifyListeners();
      }
    } catch (_) {}
  }

  // ---------------- Convenience accessors ----------------

  // Frame-derived collections are deep-copied on first access and memoized per
  // frame instance so the 1 Hz rebuild doesn't re-decode the same payload many
  // times across pages (keeps tab transitions smooth).
  Map<String, dynamic>? _cacheFrame;
  final Map<String, dynamic> _frameCache = <String, dynamic>{};

  T _memo<T>(String key, T Function() build) {
    if (!identical(_cacheFrame, frame)) {
      _frameCache.clear();
      _cacheFrame = frame;
    }
    final hit = _frameCache[key];
    if (hit != null) return hit as T;
    final v = build();
    _frameCache[key] = v;
    return v;
  }

  Map<String, dynamic> get battery => _memo('battery', () => asMap(frame['battery']));
  List<Map<String, dynamic>> get cores => _memo(
      'cores', () => asList(frame['cores']).map(asMap).toList(growable: false));
  Map<String, dynamic>? get gpu => _memo('gpu', () => asMapOrNull(frame['gpu']));
  Map<String, dynamic>? get mem => _memo('mem', () => asMapOrNull(frame['mem']));
  Map<String, dynamic> get hist => _memo('hist', () => asMap(frame['hist']));
  List<double> histDoubles(String key) => _memo(
      'hist_$key',
      () => asList(hist[key]).map((e) => asDouble(e) ?? 0).toList(growable: false));
  List<Map<String, dynamic>> get thermalAll => _memo(
      'thermalAll', () => asList(frame['thermalAll']).map(asMap).toList(growable: false));
  List<Map<String, dynamic>> get thermalTop => _memo(
      'thermalTop', () => asList(frame['thermalTop']).map(asMap).toList(growable: false));
  List<Map<String, dynamic>> get halTemps => _memo(
      'halTemps', () => asList(frame['halTemps']).map(asMap).toList(growable: false));
  List<Map<String, dynamic>> get cooling => _memo(
      'cooling', () => asList(frame['cooling']).map(asMap).toList(growable: false));
  List<Map<String, dynamic>> get thresholds => _memo(
      'thresholds', () => asList(frame['thresholds']).map(asMap).toList(growable: false));
  Map<String, dynamic> get liveSensors => _memo('liveSensors', () => asMap(frame['liveSensors']));
  Map<String, dynamic>? get shellMax => _memo('shellMax', () => asMapOrNull(frame['shellMax']));
  double? get maxThermalC => asDouble(asMapOrNull(frame['maxThermal'])?['tempC']) ?? _computedMaxThermal();
  String get maxThermalName => asMapOrNull(frame['maxThermal'])?['name']?.toString() ?? _computedMaxThermalName();

  double? _computedMaxThermal() {
    double? m;
    for (final z in thermalAll) {
      final v = asDouble(z['tempC']);
      if (v != null && (m == null || v > m)) m = v;
    }
    return m;
  }

  String _computedMaxThermalName() {
    double? m;
    String name = '—';
    for (final z in thermalAll) {
      final v = asDouble(z['tempC']);
      if (v != null && (m == null || v > m)) {
        m = v;
        name = z['name']?.toString() ?? '—';
      }
    }
    return name;
  }

  double? corePercentAt(int index) {
    final list = asList(frame['corePercent']);
    if (index < 0 || index >= list.length) return null;
    return asDouble(list[index]);
  }

  bool get rootAvailable => asBool(frame['rootAvailable']);
  bool get shizukuAuthorized => asBool(frame['shizukuAuthorized']);
  bool get shizukuActive => asBool(frame['shizukuActive']);
  bool get shizukuServiceUp => asBool(frame['shizukuServiceUp']);
  String get privTag => rootAvailable ? 'ROOT' : (shizukuAuthorized ? 'SHIZUKU' : 'FREE');

  List<Map<String, dynamic>> get remoteDevices =>
      asList(remote['devices']).map(asMap).toList(growable: false);
  bool get remoteScanning => asBool(remote['scanning']);

  // ---------------- Actions ----------------

  Future<void> refresh({bool force = true}) async {
    refreshing = true;
    barLoading.value = true;
    notifyListeners();
    try {
      final res = await _bridge.call(force ? 'forceRefresh' : 'quickRefresh');
      if (res is Map && asMap(res).isNotEmpty) {
        frame = asMap(res);
        frameTick++;
      } else {
        final snap = asMap(await _bridge.call('getSnapshot'));
        if (snap.isNotEmpty) frame = snap;
        frameTick++;
      }
    } catch (_) {
    } finally {
      refreshing = false;
      barLoading.value = false;
      notifyListeners();
    }
  }

  Future<String> oneClickAuth() async {
    try {
      final msg = (await _bridge.call('oneClickAuth'))?.toString() ?? '授权请求已发送';
      await refresh(force: false);
      return msg;
    } catch (e) {
      return '授权失败：$e';
    }
  }

  Future<void> requestShizukuPermission() async {
    try {
      await _bridge.call('requestShizukuPermission');
    } catch (_) {}
    await refresh(force: false);
  }

  Future<dynamic> launchShizuku() async {
    try {
      return await _bridge.call('launchShizuku');
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> openUrl(String url) async {
    try {
      await _bridge.call('openUrl', url);
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> getTimeInState(int core) async {
    try {
      final res = await _bridge.call('getTimeInState', core);
      return asList(res).map(asMap).toList(growable: false);
    } catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  Future<String> exportCsv() async {
    try {
      final msg = await _bridge.call('exportCsv');
      return msg?.toString() ?? 'CSV 导出完成';
    } catch (e) {
      return 'CSV 导出失败：$e';
    }
  }

  Future<void> requestBatteryWhitelist() async {
    try {
      await _bridge.call('requestBatteryWhitelist');
    } catch (_) {}
    // The user has to confirm the system dialog; poll a couple of times so the
    // switch updates without requiring an app resume.
    for (final ms in const <int>[700, 1600, 3000]) {
      await Future<void>.delayed(Duration(milliseconds: ms));
      try {
        final ok = await _bridge.call('isBatteryWhitelisted');
        batteryWhitelisted = ok == true;
        notifyListeners();
        if (batteryWhitelisted) break;
      } catch (_) {}
    }
    await refreshAgentPrefs();
  }

  Future<String> launchBrandKeepAlive(String id) async {
    try {
      final res = await _bridge.call('launchBrandKeepAlive', id);
      return res?.toString() ?? '已尝试打开系统设置';
    } catch (e) {
      return '无法打开该设置页：$e';
    }
  }

  Future<void> startMonitorScan() async {
    try {
      final r = asMap(await _bridge.call('startMonitorScan'));
      if (r.isNotEmpty) remote = r;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> stopMonitorScan() async {
    try {
      final r = asMap(await _bridge.call('stopMonitorScan'));
      if (r.isNotEmpty) remote = r;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setMonitorAutoConnect(bool v) async {
    remote = <String, dynamic>{...remote, 'autoConnect': v};
    notifyListeners();
    try {
      final r = asMap(await _bridge.call('setMonitorAutoConnect', v));
      if (r.isNotEmpty) {
        remote = r;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setMonitorAutoReconnect(bool v) async {
    remote = <String, dynamic>{...remote, 'autoReconnect': v};
    notifyListeners();
    try {
      final r = asMap(await _bridge.call('setMonitorAutoReconnect', v));
      if (r.isNotEmpty) {
        remote = r;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<String> manualAddDevice(String host, int port) async {
    try {
      final key = (await _bridge.call('manualAddDevice', <String, dynamic>{
                'host': host,
                'port': port,
              }))
              ?.toString() ??
          '';
      if (key.isEmpty) return '添加设备失败，请检查 IP 与端口';
      return '已添加设备 $host:$port';
    } catch (e) {
      return '添加设备失败：$e';
    }
  }

  Future<void> removeDevice(String key) async {
    try {
      await _bridge.call('removeDevice', key);
      final list = (remote['devices'] as List<dynamic>? ?? <dynamic>[])
          .where((e) => asMap(e)['key'] != key)
          .toList();
      remote = <String, dynamic>{...remote, 'devices': list};
      notifyListeners();
    } catch (_) {}
  }

  Future<void> connectDevice(String key) async {
    try {
      await _bridge.call('connectDevice', key);
    } catch (_) {}
  }

  Future<String> startAgent() async {
    try {
      final msg = (await _bridge.call('startAgent'))?.toString() ?? '启动中';
      await refreshAgentPrefs();
      return msg;
    } catch (e) {
      return '启动失败：$e';
    }
  }

  Future<String> stopAgent() async {
    try {
      final msg = (await _bridge.call('stopAgent'))?.toString() ?? '已停止';
      return msg;
    } catch (e) {
      return '停止失败：$e';
    }
  }

  Future<void> setAgentKeepAwake(bool v) async {
    agentKeepAwake = v;
    notifyListeners();
    try {
      await _bridge.call('setAgentKeepAwake', v);
    } catch (_) {}
  }

  Future<void> refreshAgentPrefs() async {
    try {
      final p = asMap(await _bridge.call('getAgentPrefs'));
      if (p.isNotEmpty) {
        agentKeepAwake = asBool(p['keepAwake'], agentKeepAwake);
        batteryWhitelisted = asBool(p['batteryWhitelisted'], batteryWhitelisted);
        notificationGranted = asBool(p['notificationGranted'], notificationGranted);
        notifyListeners();
      }
    } catch (_) {}
  }

  // ---------------- Sensors ----------------

  int _sensorRefs = 0;
  bool _sensorsActive = false;

  Future<void> acquireSensors() async {
    _sensorRefs++;
    if (_sensorsActive) return;
    _sensorsActive = true;
    try {
      await _bridge.call('setSensorsActive', true);
      final list = await _bridge.call('getSensorsList');
      sensorsList = asList(list).map(asMap).toList(growable: false);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> releaseSensors() async {
    if (_sensorRefs > 0) _sensorRefs--;
    if (_sensorRefs == 0 && _sensorsActive) {
      _sensorsActive = false;
      try {
        await _bridge.call('setSensorsActive', false);
      } catch (_) {}
      notifyListeners();
    }
  }

  Future<void> refreshSensorsList() async {
    try {
      final list = await _bridge.call('getSensorsList');
      sensorsList = asList(list).map(asMap).toList(growable: false);
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    _bridge.dispose();
    barLoading.dispose();
    super.dispose();
  }
}

// ---------------- Theme mapping helpers ----------------

/// Pure mapping helpers (unit-testable without pumping widgets).
ThemeMode mioThemeModeOf(String raw) {
  switch (raw) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
}

ColorStyle mioColorStyleOf(String raw) {
  switch (raw) {
    case 'tinted':
      return ColorStyle.tinted;
    case 'vivid':
      return ColorStyle.vivid;
    case 'monochrome':
      return ColorStyle.monochrome;
    default:
      return ColorStyle.soft;
  }
}

LiquidGlassQuality? mioGlassQualityOf(String raw) {
  switch (raw) {
    case 'standard':
      return LiquidGlassQuality.standard;
    case 'off':
          return LiquidGlassQuality.ultra;
    default:
      return LiquidGlassQuality.ultra;
  }
}

final Map<String, ThemeData> _mioThemeDataCache = <String, ThemeData>{};

ThemeData mioThemeDataOf(
  Brightness brightness,
  MioStore store, {
  bool? forcePureBlack,
}) {
  final seed = store.seedColorRaw;
  final style = store.colorStyle;
  final oled = (forcePureBlack ?? store.pureBlack) && brightness == Brightness.dark;
  final font = mioFontOf(store.fontStyle);
  // Rebuilding every telemetry tick used to re-run HCT seed generation in
  // ColorScheme.fromSeed twice per second; memoize the derived ThemeData.
  final key = '$brightness|$seed|$style|$oled|${font.id}';
  final cached = _mioThemeDataCache[key];
  if (cached != null) return cached;
  final scheme = ColorScheme.fromSeed(
    seedColor: Color(seed),
    brightness: brightness,
    style: mioColorStyleOf(style),
  );
  final themed = oled
      ? scheme.copyWith(
          surface: const Color(0xFF000000),
          surfaceContainerLowest: const Color(0xFF000000),
        )
      : scheme;
  final data = ThemeData(
    colorScheme: themed,
    brightness: brightness,
    fontFamily: font.family,
    fontFamilyFallback: font.fallback,
    scaffoldBackgroundColor:
        oled ? const Color(0xFF000000) : themed.surfaceContainer,
  );
  if (_mioThemeDataCache.length > 32) _mioThemeDataCache.clear();
  _mioThemeDataCache[key] = data;
  return data;
}

