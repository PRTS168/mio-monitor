import 'dart:async';
import 'package:mio_ui/bridge/mio_bridge.dart';

class FakeBridge implements MioBridge {
  final controller = StreamController<Map<String, dynamic>>.broadcast(
    sync: true,
  );
  final List<({String method, dynamic args})> calls = [];
  FutureOr<dynamic> Function(String method, dynamic args)? handler;
  Future<void>? listening;
  Future<void>? disposal;
  int disposals = 0;
  @override
  bool isDemo = false;
  @override
  Stream<Map<String, dynamic>> get events => controller.stream;
  @override
  Future<void> startListening() async {
    await listening;
  }

  @override
  Future<dynamic> call(String method, [dynamic args]) async {
    calls.add((method: method, args: args));
    if (handler != null) return handler!(method, args);
    return defaultResult(method, args);
  }

  dynamic defaultResult(String method, [dynamic args]) {
    switch (method) {
      case 'getBootstrap':
        return {
          'device': {'model': 'Test device'},
          'prefs': {'onboardDone': true},
          'frame': {'ts': 1, 'battery': <String, dynamic>{}},
        };
      case 'setPreference':
        return {asMap(args)['key']: asMap(args)['value']};
      case 'getAgentPrefs':
        return <String, dynamic>{};
      case 'getSensorsList':
        return <dynamic>[];
      default:
        return null;
    }
  }

  void emit(String type, Map<String, dynamic> data) =>
      controller.add({'type': type, 'data': data});
  @override
  Future<void> dispose() async {
    disposals++;
    await disposal;
  }
}
