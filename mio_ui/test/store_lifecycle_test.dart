import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'support/fake_bridge.dart';

void main() {
  test('disposing pending bootstrap ignores its result and notifications', () async {
    final bridge = FakeBridge();
    final boot = Completer<dynamic>();
    bridge.handler = (method, args) => method == 'getBootstrap'
        ? boot.future : bridge.defaultResult(method, args);
    final store = MioStore(bridge: bridge);
    var notifications = 0;
    store.addListener(() => notifications++);
    final init = store.init();
    await Future<void>.delayed(Duration.zero);
    store.dispose();
    boot.complete({'frame': {'ts': 10}});
    await init;
    expect(store.ready, isFalse);
    expect(store.frame, isEmpty);
    expect(notifications, 0);
    expect(bridge.controller.hasListener, isFalse);
  });

  test('disposing before listening completes cannot attach a late subscription', () async {
    final bridge = FakeBridge();
    final listening = Completer<void>();
    bridge.listening = listening.future;
    final store = MioStore(bridge: bridge);
    final init = store.init();
    store.dispose();
    listening.complete();
    await init;
    expect(bridge.calls, isEmpty);
    expect(bridge.controller.hasListener, isFalse);
  });

  test('disposing an in-flight refresh leaves disposed loading notifier untouched', () async {
    final bridge = FakeBridge();
    final sample = Completer<dynamic>();
    bridge.handler = (_, args) => sample.future;
    final store = MioStore(bridge: bridge);
    final refreshing = store.refresh();
    store.dispose();
    sample.complete({'ts': 10});
    await refreshing;
    expect(store.frame, isEmpty);
  });

  test('overlapping refresh keeps loading until both real samples finish', () async {
    final bridge = FakeBridge();
    final first = Completer<dynamic>();
    final second = Completer<dynamic>();
    var count = 0;
    bridge.handler = (_, args) => count++ == 0 ? first.future : second.future;
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    final a = store.refresh();
    final b = store.refresh();
    first.complete({'ts': 1});
    await a;
    expect(store.refreshing, isTrue);
    expect(store.barLoading.value, isTrue);
    second.complete({'ts': 2});
    await b;
    expect(store.refreshing, isFalse);
    expect(store.barLoading.value, isFalse);
    expect(store.frame['ts'], 2);
  });

  test('late refresh result cannot overwrite a newer event frame', () async {
    final bridge = FakeBridge();
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    await store.init();
    final result = Completer<dynamic>();
    bridge.handler = (_, args) => result.future;
    final refreshing = store.refresh();
    bridge.emit('frame', {'ts': 200, 'cpuTotalPercent': 80.0});
    result.complete({'ts': 100, 'cpuTotalPercent': 10.0});
    await refreshing;
    expect(store.frame['cpuTotalPercent'], 80.0);
  });

  test('initialization failure is visible and retry restores active sensor demand', () async {
    final bridge = FakeBridge();
    bridge.handler = (_, args) => throw StateError('unavailable');
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    await store.init();
    expect(store.bridgeError, isNotNull);
    expect(store.frame, isEmpty);
    expect(store.isDemo, isFalse);
    bridge.handler = null;
    await store.acquireSensors();
    await store.retryConnection();
    expect(store.bridgeError, isNull);
    expect(store.frame['ts'], 1);
    expect(bridge.calls.where((c) => c.method == 'setSensorsActive' && c.args == true), hasLength(2));
  });

  test('steady telemetry does not rebuild application appearance', () async {
    final bridge = FakeBridge();
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    await store.init();
    var changes = 0;
    store.appChanges.addListener(() => changes++);
    bridge.emit('frame', {'ts': 2});
    bridge.emit('frame', {'ts': 3});
    expect(changes, 0);
    await store.setPref('fontStyle', 'serif');
    expect(changes, greaterThan(0));
  });

  test('failed collection preserves last sample and exposes retry state', () async {
    final bridge = FakeBridge();
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    await store.init();
    bridge.handler = (_, args) => throw StateError('collection failed');
    await store.refresh();
    expect(store.frame['ts'], 1);
    expect(store.bridgeError, contains('刷新采样失败'));
    expect(store.refreshing, isFalse);
  });

  test('event and refresh delivery of the same sample advances charts once', () async {
    final bridge = FakeBridge();
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    await store.init();
    final tick = store.frameTick;
    bridge.emit('frame', {'ts': 2});
    bridge.handler = (_, args) => {'ts': 2};
    await store.refresh();
    expect(store.frameTick, tick + 1);
  });

  test('a method snapshot cannot hide a broken live event stream', () async {
    final bridge = FakeBridge();
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    await store.init();
    bridge.emit('bridge', {'connected': false, 'message': 'stream lost'});
    bridge.handler = (_, args) => {'ts': 2};
    await store.refresh();
    expect(store.bridgeError, 'stream lost');
    bridge.emit('bridge', {'connected': true});
    expect(store.bridgeError, isNull);
  });
}
