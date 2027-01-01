// Ported from FlClash lib/views/theme_summary.dart (GPL-3.0), adapted to MioStore.
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../state/mio_store.dart';
import '../../ui/icons/app_glyphs.dart';

String mioColorStyleLabel(String raw) {
  switch (raw) {
    case 'tinted':
      return '柔和着色';
    case 'vivid':
      return '鲜明饱和';
    case 'monochrome':
      return '单色水墨';
    default:
      return '柔和自然';
  }
}

class MioThemeSummary extends StatelessWidget {
  const MioThemeSummary({
    super.key,
    required this.store,
    required this.colorScheme,
    required this.floating,
    required this.screen,
  });

  final MioStore store;
  final ColorScheme colorScheme;
  final bool floating;
  final Widget screen;

  Widget _dot(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: ShapeDecoration(shape: AppShape.circle, color: color),
  );

  Widget _bar(ColorScheme colors) => Container(
    width: 26,
    height: 14,
    alignment: floating ? Alignment.center : Alignment.bottomCenter,
    decoration: ShapeDecoration(
      shape: AppShape.xs,
      color: colors.surfaceContainerHigh,
    ),
    child: Container(
      width: floating ? 21 : 26,
      height: 6,
      decoration: ShapeDecoration(
        shape: floating
            ? AppShape.full
            : AppShape.vertical(bottom: AppCorner.xs),
        color: colors.surface,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _dot(3, colorScheme.primary),
          for (var i = 0; i < 3; i++) _dot(2, colors.outline),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scale = store.customTextScale
        ? store.textScale
        : MediaQuery.textScalerOf(context).scale(1);
    final percentText = '${(scale * 100).round()}%';
    final colors = context.colorScheme;
    final mobile = ViewScope.isMobileOf(context);

    Widget capsule(Widget icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: ShapeDecoration(
        shape: AppShape.full,
        color: context.raisedSurfaceLevel.colorOf(colors),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          ExcludeSemantics(child: icon),
          Flexible(
            child: Text(
              text,
              style: AppTextStyle.footnote.of(context, emphasized: true),
            ),
          ),
        ],
      ),
    );

    const width = 120.0;
    const horizontalGap = 20.0;
    final phone = SizedBox(width: width, child: screen);
    return Padding(
      padding: context.listInsets.page(top: 4),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final stacked = constraints.maxWidth < width + horizontalGap + 170;
          final center = mobile && stacked;
          final summary = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: center
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Wrap(
                alignment: center ? WrapAlignment.center : WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 10,
                children: [
                  Text(
                    'Aa',
                    style: AppTextStyle.display.of(context, emphasized: true),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '轻点导航栏预览',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              Wrap(
                alignment: center ? WrapAlignment.center : WrapAlignment.start,
                spacing: 8,
                runSpacing: 8,
                children: [
                  capsule(
                    _dot(16, colorScheme.primary),
                    mioColorStyleLabel(store.colorStyle),
                  ),
                  capsule(_bar(colors), floating ? '浮动栏' : '固定栏'),
                  capsule(
                    const GlyphIcon(AppGlyphs.textSize, size: 16),
                    percentText,
                  ),
                ],
              ),
            ],
          );
          return Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: mobile
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            crossAxisAlignment: stacked && !mobile
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            spacing: stacked ? 16 : horizontalGap,
            children: [
              phone,
              if (stacked) summary else Flexible(child: summary),
            ],
          );
        },
      ),
    );
  }
}
