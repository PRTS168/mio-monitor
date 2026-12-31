import 'package:flutter/widgets.dart';
import 'package:prism_ui/color.dart';
import 'package:prism_ui/glyph_badge.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/list_leading_space.dart';

/// A glyph's own color, fill or size takes precedence over [toneOf].
class ListLeadingStyle extends InheritedWidget {
  const ListLeadingStyle({super.key, this.toneOf, required super.child});

  final GlyphTone Function(Glyph glyph)? toneOf;

  static ListLeadingStyle? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListLeadingStyle>();

  static Widget? apply(
    BuildContext context,
    Widget? leading, {
    required bool useItemIcon,
  }) {
    final toneOf = maybeOf(context)?.toneOf;
    if (leading case GlyphIcon(
      :final glyph,
      color: null,
      fill: null,
      size: null,
    )) {
      if (toneOf != null) return GlyphBadge(glyph: glyph, tone: toneOf(glyph));
      if (useItemIcon &&
          leading.runtimeType == GlyphIcon &&
          IconTheme.of(context).fill == 0) {
        return _ItemLineIcon(glyph, key: leading.key);
      }
    }
    return leading;
  }

  @override
  bool updateShouldNotify(ListLeadingStyle oldWidget) =>
      toneOf != oldWidget.toneOf;
}

class _ItemLineIcon extends GlyphIcon {
  const _ItemLineIcon(super.glyph, {super.key}) : super(size: 24, fill: 0);

  @override
  ListLeadingFit leadingFitIn(BuildContext context) =>
      ListLeadingFit.lineIcon(super.leadingFitIn(context).ink);
}
