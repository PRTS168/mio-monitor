import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_fonts.dart';
import 'package:mio_ui/ui/mio_haptics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Mio font presets', () {
    test('offers five distinct offline presets with a valid default', () {
      expect(mioFontOptions, hasLength(5));
      final ids = mioFontOptions.map((o) => o.id).toList();
      expect(ids.toSet(), hasLength(5));
      expect(ids, contains(kMioDefaultFontStyle));
      expect(mioFontOf(kMioDefaultFontStyle).family, 'MioNotoSansSC');
      expect(mioFontOf(null).id, kMioDefaultFontStyle);
      expect(mioFontOf('not-a-font').id, kMioDefaultFontStyle);
      expect(mioFontStyleId('serif'), 'serif');
    });

    test('every bundled preset declares a family and CJK-safe fallback', () {
      for (final option in mioFontOptions) {
        if (option.id == 'system') {
          expect(option.family, isNull);
          expect(option.fallback, isNull);
        } else {
          expect(option.family, isNot(isEmpty));
          expect(option.fallback, isNotNull);
          expect(option.subtitle.trim(), isNotEmpty);
          expect(option.sample.trim(), isNotEmpty);
        }
      }
      // Mono digits fall back to Noto Sans SC so CJK labels never render tofu.
      final mono = mioFontOf('mono');
      expect(mono.family, 'MioJetBrainsMono');
      expect(mono.fallback, contains('MioNotoSansSC'));
    });

    test('mioThemeDataOf injects the selected font family into the theme', () {
      final store = MioStore();
      addTearDown(store.dispose);
      store.prefs = <String, dynamic>{
        ...MioStore.defaultPrefs(),
        'fontStyle': 'serif',
      };
      expect(store.fontStyle, 'serif');
      final serifTheme = mioThemeDataOf(Brightness.light, store);
      expect(serifTheme.bodyTextStyle.fontFamily, 'MioNotoSerifSC');
      expect(serifTheme.displayTextStyle.fontFamily, 'MioNotoSerifSC');

      store.prefs = <String, dynamic>{...store.prefs, 'fontStyle': 'kai'};
      final kaiTheme = mioThemeDataOf(Brightness.light, store);
      expect(kaiTheme.bodyTextStyle.fontFamily, 'MioLXGWWenKai');

      store.prefs = <String, dynamic>{...store.prefs, 'fontStyle': 'mono'};
      final monoTheme = mioThemeDataOf(Brightness.light, store);
      expect(monoTheme.bodyTextStyle.fontFamily, 'MioJetBrainsMono');
      expect(
        monoTheme.bodyTextStyle.fontFamilyFallback,
        contains('MioNotoSansSC'),
      );

      store.prefs = <String, dynamic>{...store.prefs, 'fontStyle': 'system'};
      final systemTheme = mioThemeDataOf(Brightness.light, store);
      expect(systemTheme.bodyTextStyle.fontFamily, isNot('MioLXGWWenKai'));
    });
  });

  group('MioHaptics', () {
    late List<MethodCall> calls;

    setUp(() {
      MioHaptics.resetForTest();
      calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MioHaptics.nativeChannel, (call) async {
            if (call.method == 'pulse') {
              calls.add(call);
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MioHaptics.nativeChannel, null);
      MioHaptics.resetForTest();
    });

    test('maps the vocabulary to typed platform feedback', () async {
      await MioHaptics.selection();
      expect(calls.last.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.selectionClick',
      });
      MioHaptics.resetForTest();

      await MioHaptics.toggle();
      expect(calls.last.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.lightImpact',
      });
      MioHaptics.resetForTest();

      await MioHaptics.refresh();
      expect(calls.last.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.mediumImpact',
      });
      MioHaptics.resetForTest();

      await MioHaptics.confirm();
      expect(calls.last.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.mediumImpact',
      });
      MioHaptics.resetForTest();

      await MioHaptics.warning();
      expect(calls.last.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.heavyImpact',
      });
      expect(calls, hasLength(5));
    });

    test('debounces rapid pulses and respects the global switch', () async {
      await MioHaptics.selection();
      await MioHaptics.toggle();
      await MioHaptics.warning();
      expect(calls, hasLength(1));

      MioHaptics.resetForTest();
      MioHaptics.enabled = false;
      await MioHaptics.selection();
      await MioHaptics.confirm();
      expect(calls, hasLength(1));
    });

    test('defaults match AppPreferences defaults', () {
      final store = MioStore();
      addTearDown(store.dispose);
      expect(store.hapticFeedback, isTrue);
      expect(store.fontStyle, kMioDefaultFontStyle);
    });
  });
}
