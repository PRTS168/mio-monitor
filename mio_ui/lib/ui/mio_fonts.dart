import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// Selectable typography presets for Mio.
///
/// Every non-system family is bundled inside `assets/fonts/` (subset to
/// GB2312 + project glyphs, SIL OFL 1.1) so the look is identical on every
/// device and works fully offline; missing rare glyphs fall back to the
/// platform's own CJK font through [fallback].
class MioFontOption {
  const MioFontOption({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.family,
    required this.fallback,
    required this.sample,
  });

  final String id;
  final String name;
  final String subtitle;
  final String? family;
  final List<String>? fallback;
  final String sample;
}

const String kMioDefaultFontStyle = 'sans';

const List<MioFontOption> mioFontOptions = <MioFontOption>[
  MioFontOption(
    id: 'sans',
    name: '思源黑体',
    subtitle: '现代中性无衬线 · 清晰耐看（默认）',
    family: 'MioNotoSansSC',
    fallback: <String>['sans-serif'],
    sample: 'Mio 澪 · 实时监控 48.2°C',
  ),
  MioFontOption(
    id: 'serif',
    name: '思源宋体',
    subtitle: '典雅衬线 · 层次鲜明有书卷气',
    family: 'MioNotoSerifSC',
    fallback: <String>['serif', 'sans-serif'],
    sample: 'Mio 澪 · 实时监控 48.2°C',
  ),
  MioFontOption(
    id: 'kai',
    name: '霞鹜文楷',
    subtitle: '温润文楷 · 手写温度与阅读质感',
    family: 'MioLXGWWenKai',
    fallback: <String>['MioNotoSansSC', 'sans-serif'],
    sample: 'Mio 澪 · 实时监控 48.2°C',
  ),
  MioFontOption(
    id: 'mono',
    name: '等宽科技',
    subtitle: 'JetBrains Mono 数字 · 中文用思源黑体',
    family: 'MioJetBrainsMono',
    fallback: <String>['MioNotoSansSC', 'sans-serif'],
    sample: 'Mio 澪 · CPU 3904 MHz · 48.2°C',
  ),
  MioFontOption(
    id: 'system',
    name: '系统默认',
    subtitle: '跟随设备内置字体（Roboto / 厂商系统字体）',
    family: null,
    fallback: null,
    sample: 'Mio 澪 · 实时监控 48.2°C',
  ),
];

MioFontOption mioFontOf(String? id) {
  for (final option in mioFontOptions) {
    if (option.id == id) return option;
  }
  return mioFontOptions.first;
}

String mioFontStyleId(String? raw) => mioFontOf(raw).id;

/// Preview style drawn in a specific preset regardless of the active theme.
TextStyle mioFontPreviewStyle(
  BuildContext context,
  MioFontOption option, {
  required double size,
  FontWeight weight = FontWeight.w400,
  double height = 1.35,
}) {
  final scheme = context.colorScheme;
  return TextStyle(
    color: scheme.onSurface,
    fontFamily: option.family,
    fontFamilyFallback: option.fallback,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: 0,
    decoration: TextDecoration.none,
  );
}
