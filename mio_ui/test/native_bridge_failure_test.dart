import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/bridge/mio_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  testWidgets('missing Android method reports failure without invented frames', (tester) async {
    const missing = MethodChannel('test/missing');
    messenger.setMockMethodCallHandler(missing, (_) async => throw MissingPluginException());
    addTearDown(() => messenger.setMockMethodCallHandler(missing, null));
    final bridge = MioNativeBridge.testing(methods: const MethodChannel('test/missing'));
    addTearDown(() => tester.runAsync(bridge.dispose));
    final events = <Map<String, dynamic>>[];
    final sub = bridge.events.listen(events.add);
    addTearDown(sub.cancel);
    await expectLater(bridge.call('getBootstrap'), throwsStateError);
    await tester.pump(const Duration(seconds: 2));
    expect(bridge.isDemo, isFalse);
    expect(events.where((e) => e['type'] == 'frame'), isEmpty);
    expect(asMap(events.single['data'])['connected'], isFalse);
  });

  test('native event stream error is observable and can be reattached', () async {
    const channel = 'test/events';
    messenger.setMockMethodCallHandler(const MethodChannel(channel), (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel(channel), null));
    final bridge = MioNativeBridge.testing(eventChannel: const EventChannel(channel));
    addTearDown(bridge.dispose);
    final events = <Map<String, dynamic>>[];
    final sub = bridge.events.listen(events.add);
    addTearDown(sub.cancel);
    await bridge.startListening();
    await Future<void>.delayed(Duration.zero);
    await messenger.handlePlatformMessage(channel,
      const StandardMethodCodec().encodeErrorEnvelope(code: 'DISCONNECTED'), (_) {});
    await Future<void>.delayed(Duration.zero);
    expect(asMap(events.last['data'])['connected'], isFalse);
    expect(bridge.isDemo, isFalse);
    await bridge.startListening();
    await Future<void>.delayed(Duration.zero);
    await messenger.handlePlatformMessage(channel,
      const StandardMethodCodec().encodeSuccessEnvelope({'type': 'frame', 'data': {'ts': 8}}), (_) {});
    await Future<void>.delayed(Duration.zero);
    expect(events.last['type'], 'frame');
    expect(asMap(events.last['data'])['ts'], 8);
    expect(events.where((e) => e['type'] == 'bridge').last['data'], containsPair('connected', true));
  });

  testWidgets('interactive CSV save may exceed ordinary method timeout', (tester) async {
    const methods = MethodChannel('test/csv');
    final save = Completer<String>();
    messenger.setMockMethodCallHandler(methods, (_) => save.future);
    addTearDown(() => messenger.setMockMethodCallHandler(methods, null));
    final bridge = MioNativeBridge.testing(methods: methods);
    addTearDown(() => tester.runAsync(bridge.dispose));
    String? result;
    final pending = bridge.call('exportCsv').then((value) => result = value as String);
    await tester.pump(const Duration(seconds: 30));
    expect(result, isNull);
    save.complete('已导出');
    await tester.pump();
    await pending;
    expect(result, '已导出');
  });

  test('invalid non-finite platform readings remain unavailable', () {
    expect(asDouble(double.nan), isNull);
    expect(asDouble('Infinity'), isNull);
    expect(asInt(double.infinity), isNull);
    expect(asDouble(0), 0.0);
  });
}
