import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/bridge/mio_bridge.dart';
import 'package:mio_ui/pages/theme_page.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_overlays.dart';

import 'support/fake_bridge.dart';

Future<void> settleBackground(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<MioStore> openBackgroundTheme(
  WidgetTester tester,
  FakeBridge bridge,
) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MioStore(bridge: bridge);
  addTearDown(store.dispose);
  await store.init();
  await tester.pumpWidget(MioApp(store: store));
  await settleBackground(tester);
  mioPushFullPage(ThemePage(store: store));
  await settleBackground(tester);
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'background glow defaults safely for absent or invalid saved values',
    () {
      final store = MioStore(bridge: FakeBridge());
      addTearDown(store.dispose);
      expect(MioStore.defaultPrefs()['backgroundGlow'], 'soft');
      expect(store.backgroundGlow, 'soft');
      for (final value in <dynamic>[null, '', 'unsupported', 42, true]) {
        store.prefs = {'backgroundGlow': value};
        expect(store.backgroundGlow, 'soft', reason: '$value');
      }
      for (final value in ['off', 'soft', 'rich']) {
        store.prefs = {'backgroundGlow': value};
        expect(store.backgroundGlow, value);
      }
    },
  );

  test(
    'background flow is static by default and rejects non-boolean values',
    () {
      final store = MioStore(bridge: FakeBridge());
      addTearDown(store.dispose);
      expect(MioStore.defaultPrefs()['backgroundFlow'], isFalse);
      expect(store.backgroundFlow, isFalse);
      for (final value in <dynamic>[null, '', 'true', 1, false]) {
        store.prefs = {'backgroundFlow': value};
        expect(store.backgroundFlow, isFalse, reason: '$value');
      }
      store.prefs = {'backgroundFlow': true};
      expect(store.backgroundFlow, isTrue);
    },
  );

  test(
    'background choices cross the preference bridge and restore on bootstrap',
    () async {
      final saved = <String, dynamic>{};
      FakeBridge makeBridge() {
        final bridge = FakeBridge();
        bridge.handler = (method, args) {
          if (method == 'getBootstrap') {
            final boot = asMap(bridge.defaultResult(method, args));
            return {
              ...boot,
              'prefs': {...asMap(boot['prefs']), ...saved},
            };
          }
          if (method == 'setPreference') {
            final update = asMap(args);
            saved[update['key'].toString()] = update['value'];
            return {...saved};
          }
          return bridge.defaultResult(method, args);
        };
        return bridge;
      }

      final first = MioStore(bridge: makeBridge());
      addTearDown(first.dispose);
      await first.init();
      await first.setPref('backgroundGlow', 'rich');
      await first.setPref('backgroundFlow', true);
      expect(first.backgroundGlow, 'rich');
      expect(first.backgroundFlow, isTrue);
      expect(saved['backgroundGlow'], 'rich');
      expect(saved['backgroundFlow'], isTrue);

      final restored = MioStore(bridge: makeBridge());
      addTearDown(restored.dispose);
      await restored.init();
      expect(restored.backgroundGlow, 'rich');
      expect(restored.backgroundFlow, isTrue);
      await restored.setPref('backgroundGlow', 'unsupported');
      expect(restored.backgroundGlow, 'soft');
      expect(saved['backgroundGlow'], 'soft');
      await restored.setPref('backgroundGlow', null);
      expect(restored.backgroundGlow, 'soft');
      await restored.setPref('backgroundFlow', false);
      expect(restored.backgroundFlow, isFalse);
      expect(saved['backgroundFlow'], isFalse);
      await restored.setPref('backgroundFlow', 'true');
      expect(restored.backgroundFlow, isFalse);
      expect(saved['backgroundFlow'], isFalse);
      await restored.setPref('backgroundFlow', null);
      expect(restored.backgroundFlow, isFalse);
    },
  );

  testWidgets('theme color card offers persistent glow strength options', (
    tester,
  ) async {
    final bridge = FakeBridge();
    final store = await openBackgroundTheme(tester, bridge);
    final option = find.byKey(const ValueKey('background-glow-options'));
    final scrollable = find
        .descendant(
          of: find.byType(ThemePage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(option, 180, scrollable: scrollable);
    await settleBackground(tester);
    expect(find.text('跟随种子色与色彩风格，纯黑模式下隐藏'), findsOneWidget);
    await tester.tap(find.text('背景光效'));
    await settleBackground(tester);
    await tester.tap(find.text('浓郁').last);
    await settleBackground(tester);
    expect(store.backgroundGlow, 'rich');
    expect(
      bridge.calls.any(
        (call) =>
            call.method == 'setPreference' &&
            asMap(call.args)['key'] == 'backgroundGlow' &&
            asMap(call.args)['value'] == 'rich',
      ),
      isTrue,
    );
    await tester.tap(find.text('背景光效'));
    await settleBackground(tester);
    await tester.tap(find.text('关闭').last);
    await settleBackground(tester);
    expect(store.backgroundGlow, 'off');
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme color card toggles background flow independently', (
    tester,
  ) async {
    final bridge = FakeBridge();
    final store = await openBackgroundTheme(tester, bridge);
    final toggle = find.byKey(const ValueKey('background-flow-toggle'));
    final scrollable = find
        .descendant(
          of: find.byType(ThemePage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(toggle, 180, scrollable: scrollable);
    await settleBackground(tester);
    expect(find.text('缓慢流动，减少动效时保持静止'), findsOneWidget);
    expect(store.backgroundFlow, isFalse);
    await tester.tap(find.text('动态流动'));
    await settleBackground(tester);
    expect(store.backgroundFlow, isTrue);
    expect(store.backgroundGlow, 'soft');
    expect(
      bridge.calls.any(
        (call) =>
            call.method == 'setPreference' &&
            asMap(call.args)['key'] == 'backgroundFlow' &&
            asMap(call.args)['value'] == true,
      ),
      isTrue,
    );
    await tester.tap(find.text('动态流动'));
    await settleBackground(tester);
    expect(store.backgroundFlow, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restore default appearance resets background glow and flow', (
    tester,
  ) async {
    final bridge = FakeBridge();
    final store = await openBackgroundTheme(tester, bridge);
    await store.setPref('backgroundGlow', 'rich');
    await store.setPref('backgroundFlow', true);
    await settleBackground(tester);
    await tester.tap(find.byTooltip('恢复默认外观'));
    await settleBackground(tester);
    expect(find.textContaining('色彩风格、背景光效与动态流动'), findsOneWidget);
    await tester.tap(find.text('恢复默认').last);
    await settleBackground(tester);
    expect(store.backgroundGlow, 'soft');
    expect(store.backgroundFlow, isFalse);
    expect(
      bridge.calls.any(
        (call) =>
            call.method == 'setPreference' &&
            asMap(call.args)['key'] == 'backgroundGlow' &&
            asMap(call.args)['value'] == 'soft',
      ),
      isTrue,
    );
    expect(
      bridge.calls.any(
        (call) =>
            call.method == 'setPreference' &&
            asMap(call.args)['key'] == 'backgroundFlow' &&
            asMap(call.args)['value'] == false,
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
