import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/bridge/mio_bridge.dart';
import 'package:mio_ui/pages/onboarding_sheet.dart';
import 'package:mio_ui/pages/settings_page.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:prism_ui/prism_ui.dart';

import 'support/fake_bridge.dart';

class _SavedPreferences {
  final values = <String, dynamic>{'showArtwork': false};
  final onboardingWrites = <dynamic>[];
  bool failBootstrap = false;

  FakeBridge createBridge() {
    final bridge = FakeBridge();
    bridge.handler = (method, args) {
      if (method == 'getBootstrap') {
        if (failBootstrap) throw StateError('Bootstrap unavailable');
        return {
          ...asMap(bridge.defaultResult(method, args)),
          'prefs': Map<String, dynamic>.from(values),
        };
      }
      if (method == 'setPreference') {
        final update = asMap(args);
        final key = update['key'].toString();
        values[key] = update['value'];
        if (key == 'onboardDone') onboardingWrites.add(update['value']);
        return Map<String, dynamic>.from(values);
      }
      return bridge.defaultResult(method, args);
    };
    return bridge;
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 180));
  }
}

Future<MioStore> _openApp(
  WidgetTester tester,
  _SavedPreferences preferences, {
  bool initialize = true,
}) async {
  final store = MioStore(bridge: preferences.createBridge());
  addTearDown(store.dispose);
  if (initialize) await store.init();
  await tester.pumpWidget(MioApp(store: store));
  await _settle(tester);
  return store;
}

Future<MioStore> _restartApp(
  WidgetTester tester,
  MioStore previous,
  _SavedPreferences preferences,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await _settle(tester);
  previous.dispose();
  return _openApp(tester, preferences);
}

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(420, 900);
    view.devicePixelRatio = 1;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  testWidgets('first display is saved without pressing start using', (
    tester,
  ) async {
    final preferences = _SavedPreferences();
    final store = await _openApp(tester, preferences);

    expect(find.byType(MioOnboardingSheet), findsOneWidget);
    expect(store.onboardDone, isTrue);
    expect(preferences.values['onboardDone'], isTrue);
    expect(preferences.onboardingWrites, [true]);
    expect(tester.takeException(), isNull);
  });

  for (final dismissal in ['system back', 'sheet drag']) {
    testWidgets('$dismissal does not repeat onboarding on later launches', (
      tester,
    ) async {
      final preferences = _SavedPreferences();
      var store = await _openApp(tester, preferences);
      expect(find.byType(MioOnboardingSheet), findsOneWidget);

      if (dismissal == 'system back') {
        await tester.binding.handlePopRoute();
      } else {
        // The sheet's drag surface receives gestures over the visual handle.
        await tester.flingFrom(
          tester.getRect(find.byType(SheetDragHandle).last).center,
          const Offset(0, 700),
          1800,
        );
      }
      await _settle(tester);
      expect(find.byType(MioOnboardingSheet), findsNothing);

      for (var launch = 0; launch < 3; launch++) {
        store = await _restartApp(tester, store, preferences);
        expect(store.onboardDone, isTrue);
        expect(find.byType(MioOnboardingSheet), findsNothing);
      }
      expect(preferences.onboardingWrites, [true]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('settings can reopen a saved guide without enabling auto show', (
    tester,
  ) async {
    final preferences = _SavedPreferences()..values['onboardDone'] = true;
    var store = await _openApp(tester, preferences);
    expect(find.byType(MioOnboardingSheet), findsNothing);
    expect(preferences.onboardingWrites, isEmpty);

    await tester.tap(find.byTooltip('设置').last);
    await _settle(tester);
    final guide = find.descendant(
      of: find.byType(SettingsPage),
      matching: find.text('使用引导'),
    );
    final scrollable = find
        .descendant(
          of: find.byType(SettingsPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(guide, 220, scrollable: scrollable);
    await Scrollable.ensureVisible(tester.element(guide), alignment: 0.5);
    await _settle(tester);
    await tester.tap(guide);
    await _settle(tester);
    expect(find.byType(MioOnboardingSheet), findsOneWidget);

    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(MioOnboardingSheet), findsNothing);
    expect(preferences.values['onboardDone'], isTrue);
    expect(preferences.onboardingWrites, isEmpty);

    store = await _restartApp(tester, store, preferences);
    expect(store.onboardDone, isTrue);
    expect(find.byType(MioOnboardingSheet), findsNothing);
    expect(preferences.onboardingWrites, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('waiting for or failing bootstrap does not consume the guide', (
    tester,
  ) async {
    final preferences = _SavedPreferences()..failBootstrap = true;
    final store = await _openApp(tester, preferences, initialize: false);
    expect(find.byType(MioOnboardingSheet), findsNothing);
    expect(preferences.onboardingWrites, isEmpty);

    await store.init();
    await _settle(tester);
    expect(store.bridgeError, isNotNull);
    expect(find.byType(MioOnboardingSheet), findsNothing);
    expect(preferences.onboardingWrites, isEmpty);

    preferences.failBootstrap = false;
    await store.retryConnection();
    await _settle(tester);
    expect(store.bridgeError, isNull);
    expect(find.byType(MioOnboardingSheet), findsOneWidget);
    expect(preferences.onboardingWrites, [true]);
    expect(tester.takeException(), isNull);
  });
}
