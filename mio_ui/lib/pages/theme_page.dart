import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_fonts.dart';
import '../ui/mio_haptics.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';
import 'theme/theme_choice.dart';
import 'theme/theme_live_preview.dart';
import 'theme/theme_preview.dart';
import 'theme/theme_section.dart';
import 'theme/theme_summary.dart';

/// 1:1 structural port of FlClash's ThemeView adapted to MioMonitor preferences.
class ThemePage extends StatelessWidget {
  const ThemePage({super.key, required this.store});

  final MioStore store;

  ColorScheme _schemeFor(Brightness b, {bool? pureBlack, Color? color}) =>
      mioPreviewSchemeOf(store, b, pureBlack: pureBlack, seedOverride: color);

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final floating = store.floatingBar;
    final glass = mioGlassQualityOf(store.glassQuality) != null;
    final scheme = context.colorScheme;
    final currentBright = Theme.of(context).brightness;

    Widget miniFor(bool f, {bool? lg, int selected = 0}) => MiniScreenThumb(
      screen: MiniScreen(
        colorScheme: _schemeFor(currentBright),
        floatingBar: f,
        liquidGlass: lg ?? glass,
        selected: selected,
      ),
    );

    return MioPageScaffold(
      title: '主题与外观',
      store: store,
      onRefresh: null,
      actions: [
        IconButtonData(
          glyph: AppGlyphs.reset,
          tooltip: '恢复默认外观',
          onPressed: () async {
            final ok = await showMioConfirm(
              '恢复默认外观',
              '将重置主题模式、种子色、色彩风格、背景光效与动态流动、纯黑、液态玻璃、字体样式、震动反馈、底栏与切页动画为默认值，确定继续吗？',
              confirmText: '恢复默认',
            );
            if (!ok) return;
            await store.setPref('themeMode', 'system');
            await store.setPref('seedColor', -13931344);
            await store.setPref('colorStyle', 'soft');
            await store.setPref('backgroundGlow', 'soft');
            await store.setPref('backgroundFlow', false);
            await store.setPref('pureBlack', false);
            await store.setPref('glassQuality', 'ultra');
            await store.setPref('floatingBar', true);
            await store.setPref('tabAnimation', 'slide');
            await store.setPref('reduceMotion', false);
            await store.setPref('customTextScale', false);
            await store.setPref('textScale', 1.0);
            await store.setPref('fontStyle', kMioDefaultFontStyle);
            await store.setPref('hapticFeedback', true);
            MioHaptics.enabled = true;
            MioHaptics.success();
            showMioBanner('已恢复默认外观', level: BannerLevel.success);
          },
        ),
      ],
      children: [
        // Top live preview + text/mode summary
        ThemeLivePreview(store: store),

        _buildThemeModeGroup(context, miniFor),

        const SizedBox(height: infoSectionSpacing),

        PreviewChoiceGroup<bool>(
          info: const Info(label: 'OLED 纯黑模式', glyph: AppGlyphs.pureBlack),
          value: store.pureBlack,
          choices: [
            PreviewChoice(
              value: false,
              label: '标准深色',
              pictogram: MiniScreenThumb(
                screen: MiniScreen(
                  colorScheme: _schemeFor(Brightness.dark, pureBlack: false),
                  floatingBar: floating,
                  liquidGlass: glass,
                ),
              ),
            ),
            PreviewChoice(
              value: true,
              label: '纯黑 OLED',
              pictogram: MiniScreenThumb(
                screen: MiniScreen(
                  colorScheme: _schemeFor(Brightness.dark, pureBlack: true),
                  floatingBar: floating,
                  liquidGlass: glass,
                ),
              ),
            ),
          ],
          onChanged: (v) => store.setPref('pureBlack', v),
        ),

        const SizedBox(height: infoSectionSpacing),

        _buildPrimaryColorSection(context),

        const SizedBox(height: infoSectionSpacing),

        PreviewChoiceGroup<bool>(
          info: const Info(label: '底部导航栏样式', glyph: AppGlyphs.navigationBar),
          value: floating,
          choices: [
            PreviewChoice(
              value: true,
              label: '浮动 Dock',
              pictogram: miniFor(true),
            ),
            PreviewChoice(
              value: false,
              label: '贴底导航栏',
              pictogram: MiniScreenThumb(
                screen: MiniScreen(
                  colorScheme: scheme,
                  floatingBar: false,
                  liquidGlass: false,
                ),
              ),
            ),
          ],
          onChanged: (v) => store.setPref('floatingBar', v),
        ),

        const SizedBox(height: infoSectionSpacing),

        PreviewChoiceGroup<String>(
          info: const Info(label: '标签页切换动画', glyph: AppGlyphs.motion),
          value: store.tabAnimation == 'slide' ? 'slide' : 'fade',
          choices: [
            for (final ta in ['slide', 'fade'])
              PreviewChoice(
                value: ta,
                label: ta == 'slide' ? '滑动' : '淡入',
                pictogram: MiniScreenThumb(
                  screen: MiniScreen(
                    colorScheme: scheme,
                    floatingBar: floating,
                    liquidGlass: glass,
                    selected: 1,
                    previous: 0,
                    progress: 0.55,
                    tabAnimation: ta == 'slide'
                        ? TabAnimation.slide
                        : TabAnimation.fade,
                  ),
                ),
              ),
          ],
          onChanged: (v) {
            store.setPref('tabAnimation', v);
          },
        ),

        const SizedBox(height: infoSectionSpacing),

        PreviewChoiceGroup<String>(
          info: const Info(label: '玻璃细节', glyph: AppGlyphs.liquidGlass),
          value: store.glassQuality,
          choices: [
            for (final mode in const ['standard', 'ultra'])
              PreviewChoice(
                value: mode,
                label: switch (mode) {
                  'standard' => '标准',
                  _ => '精细',
                },
                pictogram: MiniScreenThumb(
                  screen: MiniScreen(
                    colorScheme: scheme,
                    floatingBar: true,
                    liquidGlass: true,
                    selected: 1,
                  ),
                ),
              ),
          ],
          onChanged: (v) => store.setPref('glassQuality', v),
        ),

        const SizedBox(height: infoSectionSpacing),

        InfoSection(
          info: const Info(label: '动效与显示', glyph: AppGlyphs.sliders),
          child: generateGroup([
            MioListItem.toggle(
              title: const Text('减少动效'),
              subtitle: const Text('关闭弹跳、缩放与切页过渡，始终遵循系统设置'),
              value: store.reduceMotion,
              onChanged: (v) => store.setPref('reduceMotion', v),
            ),
            MioListItem.toggle(
              title: const Text('震动反馈'),
              subtitle: const Text('切页、开关、滑块与刷新触感'),
              value: store.hapticFeedback,
              onChanged: (v) {
                store.setPref('hapticFeedback', v);
                MioHaptics.enabled = v;
                if (v) MioHaptics.selection();
              },
            ),
            MioListItem.toggle(
              title: const Text('页面插画'),
              subtitle: const Text('在传感器和使用引导中显示插画'),
              value: store.showArtwork,
              onChanged: (v) => store.setPref('showArtwork', v),
            ),
            MioListItem.toggle(
              title: const Text('展开宽屏侧边栏'),
              value: store.sidebarExpanded,
              onChanged: (v) => store.setPref('sidebarExpanded', v),
            ),
          ]),
        ),

        const SizedBox(height: infoSectionSpacing),

        _FontSection(store: store),

        const SizedBox(height: infoSectionSpacing),

        _TextScaleSection(store: store),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildThemeModeGroup(
    BuildContext context,
    Widget Function(bool f) miniFor,
  ) {
    final floating = store.floatingBar;
    final glass = mioGlassQualityOf(store.glassQuality) != null;
    Widget lightS() => MiniScreen(
      colorScheme: _schemeFor(Brightness.light),
      floatingBar: floating,
      liquidGlass: glass,
    );
    Widget darkS() => MiniScreen(
      colorScheme: _schemeFor(Brightness.dark),
      floatingBar: floating,
      liquidGlass: glass,
    );
    return PreviewChoiceGroup<String>(
      info: const Info(label: '外观模式', glyph: AppGlyphs.sun),
      value: store.themeMode,
      choices: [
        PreviewChoice(
          value: 'system',
          label: '跟随系统',
          pictogram: MiniScreenThumb(
            screen: MiniSplitScreen(light: lightS(), dark: darkS()),
          ),
        ),
        PreviewChoice(
          value: 'light',
          label: '浅色模式',
          pictogram: MiniScreenThumb(screen: lightS()),
        ),
        PreviewChoice(
          value: 'dark',
          label: '深色模式',
          pictogram: MiniScreenThumb(screen: darkS()),
        ),
      ],
      onChanged: (v) => store.setPref('themeMode', v),
    );
  }

  Widget _buildPrimaryColorSection(BuildContext context) {
    final colors = <int>[
      0xFF2B6CB0, // Mio 蓝
      0xFF6750A4, // 莫奈紫
      0xFF006A6A, // 青碧
      0xFF386A20, // 苔绿
      0xFF9A4057, // 茜红
      0xFF8B4A00, // 琥珀棕
      0xFF0061A4, // 晴空蓝
      0xFF5D5FEF, // 靛蓝
    ];
    if (!colors.contains(store.seedColorRaw)) {
      colors.add(store.seedColorRaw);
    }
    final selected = store.seedColorRaw;
    return InfoSection(
      info: const Info(label: '主题种子色与色彩风格', glyph: AppGlyphs.palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: ShapeDecoration(
              color: context.raisedSurfaceLevel.colorOf(context.colorScheme),
              shape: AppShape.all(AppCorner.listGroup),
            ),
            child: SurfaceScope(
              level: context.raisedSurfaceLevel,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in colors)
                    _ColorSwatch(
                      color: Color(c),
                      isSelected: c == selected,
                      label: _hexOf(c),
                      onPressed: () => store.setPref('seedColor', c),
                      menuItems: [
                        PopupMenuItem(
                          label: '设为全局种子色',
                          glyph: AppGlyphs.check,
                          onPressed: () => store.setPref('seedColor', c),
                        ),
                        PopupMenuItem(
                          label: '复制色值 ${_hexOf(c)}',
                          glyph: AppGlyphs.copy,
                          onPressed: () => copyMioText(_hexOf(c)),
                        ),
                      ],
                    ),
                  _AddColorButton(
                    onPressed: () => _showColorPickerSheet(context),
                  ),
                ],
              ),
            ),
          ),
          generateGroup([
            MioListItem.options(
              title: const Text('色彩生成风格'),
              subtitle: Text(mioColorStyleLabel(store.colorStyle)),
              options: const ['soft', 'tinted', 'vivid', 'monochrome'],
              value: store.colorStyle,
              textBuilder: mioColorStyleLabel,
              onChanged: (v) => store.setPref('colorStyle', v),
            ),
            MioListItem<String>.options(
              key: const ValueKey('background-glow-options'),
              title: const Text('背景光效'),
              subtitle: const Text('跟随种子色与色彩风格，纯黑模式下隐藏'),
              options: const ['off', 'soft', 'rich'],
              value: store.backgroundGlow,
              textBuilder: (value) => switch (value) {
                'off' => '关闭',
                'rich' => '浓郁',
                _ => '柔和',
              },
              onChanged: (value) => store.setPref('backgroundGlow', value),
            ),
            MioListItem.toggle(
              key: const ValueKey('background-flow-toggle'),
              title: const Text('动态流动'),
              subtitle: const Text('缓慢流动，减少动效时保持静止'),
              value: store.backgroundFlow,
              onChanged: (value) => store.setPref('backgroundFlow', value),
            ),
          ]),
        ],
      ),
    );
  }

  void _showColorPickerSheet(BuildContext context) {
    showSnapSheet<void>(
      context,
      builder: (context, controller) {
        return _CustomColorPicker(
          store: store,
          initialColor: Color(store.seedColorRaw),
        );
      },
    );
  }

  static String _hexOf(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.isSelected,
    required this.label,
    required this.onPressed,
    this.menuItems,
  });

  static const double size = 44;
  static const double dot = 32;
  static const double _ring = 2.5;
  static const _duration = Duration(milliseconds: 200);

  final Color? color;
  final bool isSelected;
  final String label;
  final VoidCallback onPressed;
  final List<PopupMenuItem>? menuItems;

  @override
  Widget build(BuildContext context) {
    final fill = color!;
    final selected = isSelected;
    final check = ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF000000);
    Widget swatch = SizedBox.square(
      dimension: size,
      child: PressSurface(
        fill: Colors.transparent,
        shape: AppShape.circle,
        ringStandsOff: selected,
        selected: selected,
        childFills: true,
        onPressed: onPressed,
        child: Semantics(
          label: label,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedOpacity(
                opacity: selected ? 1 : 0,
                duration: _duration,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: AppShape.circle.copyWith(
                      side: BorderSide(color: fill, width: _ring),
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              SizedBox.square(
                dimension: dot,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: fill,
                    shape: AppShape.circle,
                  ),
                ),
              ),
              AnimatedScale(
                scale: selected ? 1 : 0,
                duration: _duration,
                curve: Curves.easeOutBack,
                child: GlyphIcon(
                  AppGlyphs.check,
                  size: 18,
                  fill: 1,
                  color: check,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final items = menuItems;
    if (items != null && items.isNotEmpty) {
      swatch = ContextMenuRegion(menuItems: items, child: swatch);
    }
    return swatch;
  }
}

class _AddColorButton extends StatelessWidget {
  const _AddColorButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '自定义颜色',
      child: SizedBox.square(
        dimension: _ColorSwatch.size,
        child: PressSurface(
          fill: Colors.transparent,
          shape: AppShape.circle,
          childFills: true,
          onPressed: onPressed,
          child: Center(
            child: Container(
              width: _ColorSwatch.dot,
              height: _ColorSwatch.dot,
              decoration: ShapeDecoration(
                color: context.raisedSurfaceLevel.next.colorOf(
                  context.colorScheme,
                ),
                shape: AppShape.circle,
              ),
              child: GlyphIcon(
                AppGlyphs.add,
                size: 20,
                color: context.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomColorPicker extends StatefulWidget {
  const _CustomColorPicker({required this.store, required this.initialColor});

  final MioStore store;
  final Color initialColor;

  @override
  State<_CustomColorPicker> createState() => _CustomColorPickerState();
}

class _CustomColorPickerState extends State<_CustomColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initialColor);

  Color get _color => _hsv.toColor().withValues(alpha: 1);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final argb = _color.toARGB32() & 0xFFFFFFFF;
    return MioPageScaffold(
      title: '自定义种子色',
      store: widget.store,
      actions: [
        IconButtonData(
          glyph: AppGlyphs.check,
          tooltip: '应用颜色',
          onPressed: () {
            widget.store.setPref('seedColor', argb);
            Navigator.of(context).maybePop();
            showMioBanner(
              '种子色已更新为 ${ThemePage._hexOf(argb)}',
              level: BannerLevel.success,
            );
          },
        ),
      ],
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: ShapeDecoration(
                      color: _color,
                      shape: AppShape.all(AppCorner.md),
                      shadows: dockShadows(scheme),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '预览种子色',
                          style: AppTextStyle.headline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ThemePage._hexOf(argb),
                          style: AppTextStyle.title3
                              .of(context)
                              .toTabular
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _previewScreen(Brightness.light),
            const SizedBox(width: 20),
            _previewScreen(Brightness.dark),
          ],
        ),
        mioAnimatedSection(
          title: 'HSV 色彩调节',
          items: [
            _sliderTile(
              context,
              label: '色相 Hue',
              valueText: '${_hsv.hue.round()}°',
              value: _hsv.hue,
              max: 360,
              onChanged: (v) => setState(() => _hsv = _hsv.withHue(v)),
            ),
            _sliderTile(
              context,
              label: '饱和度 Saturation',
              valueText: '${(_hsv.saturation * 100).round()}%',
              value: _hsv.saturation,
              max: 1,
              onChanged: (v) => setState(() => _hsv = _hsv.withSaturation(v)),
            ),
            _sliderTile(
              context,
              label: '明度 Value',
              valueText: '${(_hsv.value * 100).round()}%',
              value: _hsv.value,
              max: 1,
              onChanged: (v) => setState(() => _hsv = _hsv.withValue(v)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: FilledButton(
            onPressed: () {
              widget.store.setPref('seedColor', argb);
              Navigator.of(context).maybePop();
            },
            child: const Text('应用为全局主题色'),
          ),
        ),
      ],
    );
  }

  Widget _previewScreen(Brightness b) {
    final cs = mioPreviewSchemeOf(widget.store, b, seedOverride: _color);
    return Container(
      width: 112,
      height: 160,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        shape: AppShape.md,
        shadows: dockShadows(context.colorScheme),
      ),
      child: MiniScreen(
        colorScheme: cs,
        floatingBar: widget.store.floatingBar,
        liquidGlass: mioGlassQualityOf(widget.store.glassQuality) != null,
      ),
    );
  }

  Widget _sliderTile(
    BuildContext context, {
    required String label,
    required String valueText,
    required double value,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: AppTextStyle.body.of(context)),
              Text(
                valueText,
                style: AppTextStyle.body
                    .of(context, emphasized: true)
                    .toTabular,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Slider(
            value: value.clamp(0.0, max),
            min: 0,
            max: max,
            label: valueText,
            onChanged: onChanged,
            onChangeEnd: (_) => MioHaptics.selection(),
          ),
        ],
      ),
    );
  }
}

class _FontSection extends StatelessWidget {
  const _FontSection({required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final currentId = mioFontStyleId(store.fontStyle);
    return InfoSection(
      info: const Info(label: '字体样式', glyph: AppGlyphs.font),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          generateGroup([
            for (final option in mioFontOptions)
              Builder(
                builder: (context) {
                  final selected = option.id == currentId;
                  return MioListItem(
                    title: Text(
                      option.name,
                      style:
                          mioFontPreviewStyle(
                            context,
                            option,
                            size: 16,
                            weight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            height: 1.25,
                          ).copyWith(
                            color: selected ? scheme.primary : scheme.onSurface,
                          ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          Text(
                            option.sample,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                mioFontPreviewStyle(
                                  context,
                                  option,
                                  size: 14,
                                  weight: FontWeight.w400,
                                  height: 1.3,
                                ).copyWith(
                                  color: selected
                                      ? scheme.onSurface
                                      : scheme.onSurfaceVariant,
                                ),
                          ),
                          Text(
                            option.subtitle,
                            style: AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    trailing: AnimatedOpacity(
                      opacity: selected ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: GlyphIcon(
                        AppGlyphs.check,
                        size: 20,
                        color: scheme.primary,
                      ),
                    ),
                    onTap: () => store.setPref('fontStyle', option.id),
                  );
                },
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              '字体均已离线内置（SIL OFL 1.1），切换即时生效并随主题平滑交叉淡化。',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _TextScaleSection extends StatefulWidget {
  const _TextScaleSection({required this.store});

  final MioStore store;

  @override
  State<_TextScaleSection> createState() => _TextScaleSectionState();
}

class _TextScaleSectionState extends State<_TextScaleSection> {
  double? _draft;
  int? _scaleStep;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final enabled = store.customTextScale;
    final scale = (_draft ?? store.textScale).clamp(0.8, 1.4);
    final percent = '${(scale * 100).round()}%';
    final scheme = context.colorScheme;
    final level = context.surfaceLevel;

    return InfoSection(
      info: const Info(label: '文字大小', glyph: AppGlyphs.textSize),
      child: generateGroup([
        MioListItem.toggle(
          title: const Text('自定义文字缩放'),
          subtitle: const Text('覆盖系统默认字号缩放比例'),
          value: enabled,
          onChanged: (v) {
            _draft = null;
            store.setPref('customTextScale', v);
          },
        ),
        if (enabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topLeft,
                        child: MediaQuery(
                          data: MediaQuery.of(
                            context,
                          ).copyWith(textScaler: TextScaler.linear(scale)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Text(
                                'Aa',
                                style: AppTextStyle.title3.of(context),
                              ),
                              Text(
                                '温度与频率',
                                style: AppTextStyle.subheadline
                                    .of(context)
                                    .copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: ShapeDecoration(
                        color: level.next.colorOf(scheme),
                        shape: AppShape.full,
                      ),
                      child: Text(
                        percent,
                        style: AppTextStyle.subheadline
                            .of(context, emphasized: true)
                            .toTabular,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Slider(
                  value: scale,
                  min: 0.8,
                  max: 1.4,
                  divisions: 12,
                  label: percent,
                  onChanged: (v) {
                    final step = ((v - 0.8) / 0.05).round();
                    if (step != _scaleStep) {
                      _scaleStep = step;
                      MioHaptics.selection();
                    }
                    setState(() => _draft = v);
                  },
                  onChangeEnd: (v) {
                    MioHaptics.selection();
                    setState(() {
                      _draft = null;
                      _scaleStep = null;
                    });
                    store.setPref(
                      'textScale',
                      double.parse(v.toStringAsFixed(2)),
                    );
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '80%',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    TextButton(
                      onPressed: () => store.setPref('textScale', 1.0),
                      child: const Text('重置为 100%'),
                    ),
                    Text(
                      '140%',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ]),
    );
  }
}
