import 'dart:ui' show Brightness, Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/l10n/mio_ui_l10n.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:prism_ui/prism_ui.dart';

void main() {
  group('Theme mapping helpers', () {
    test('mioThemeModeOf maps strings to PrismApp ThemeMode', () {
      expect(mioThemeModeOf('light'), ThemeMode.light);
      expect(mioThemeModeOf('dark'), ThemeMode.dark);
      expect(mioThemeModeOf('system'), ThemeMode.system);
      expect(mioThemeModeOf('unknown'), ThemeMode.system);
    });

    test('mioColorStyleOf maps strings to ColorStyle', () {
      expect(mioColorStyleOf('soft'), ColorStyle.soft);
      expect(mioColorStyleOf('tinted'), ColorStyle.tinted);
      expect(mioColorStyleOf('vivid'), ColorStyle.vivid);
      expect(mioColorStyleOf('monochrome'), ColorStyle.monochrome);
      expect(mioColorStyleOf('other'), ColorStyle.soft);
    });

    test('mioGlassQualityOf maps strings to LiquidGlassQuality', () {
      expect(mioGlassQualityOf('off'), LiquidGlassQuality.ultra);
      expect(mioGlassQualityOf('standard'), LiquidGlassQuality.standard);
      expect(mioGlassQualityOf('ultra'), LiquidGlassQuality.ultra);
      expect(mioGlassQualityOf('unknown'), LiquidGlassQuality.ultra);
    });

    test('mioThemeDataOf pureBlack forces OLED black only in dark mode', () {
      final store = MioStore();
      final normalDark = mioThemeDataOf(Brightness.dark, store);
      expect(normalDark.brightness, Brightness.dark);
      expect(normalDark.colorScheme.surface, isNot(const Color(0xFF000000)));

      final oledDark = mioThemeDataOf(Brightness.dark, store, forcePureBlack: true);
      expect(oledDark.colorScheme.surface, const Color(0xFF000000));
      expect(oledDark.scaffoldBackgroundColor, const Color(0xFF000000));

      final oledLight = mioThemeDataOf(Brightness.light, store, forcePureBlack: true);
      expect(oledLight.colorScheme.surface, isNot(const Color(0xFF000000)));
      store.dispose();
    });
  });

  group('MioUiLocalizations', () {
    test('all 20 UiLocalizations getters return non-empty strings', () {
      const l10n = MioUiLocalizations(true);
      final values = <String>[
        l10n.back,
        l10n.cancel,
        l10n.clearSearch,
        l10n.close,
        l10n.copy,
        l10n.cut,
        l10n.dialog,
        l10n.hidePassword,
        l10n.more,
        l10n.noSearchResults,
        l10n.paste,
        l10n.reset,
        l10n.select,
        l10n.search,
        l10n.selectAll,
        l10n.showLess,
        l10n.showMore,
        l10n.showPassword,
        l10n.sort,
        l10n.submit,
      ];
      expect(values.length, 20);
      for (final v in values) {
        expect(v.trim().isNotEmpty, isTrue);
      }
    });
  });
}
