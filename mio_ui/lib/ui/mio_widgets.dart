import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../state/mio_store.dart';
import 'icons/app_glyphs.dart';

String fmtNum(double? v, [int digits = 1, String fallback = '—']) {
  if (v == null || v.isNaN || v.isInfinite) return fallback;
  return v.toStringAsFixed(digits);
}

Color tempColorOf(BuildContext context, double? t) {
  final scheme = context.colorScheme;
  if (t == null) return scheme.onSurfaceVariant;
  if (t >= 85) return scheme.error;
  if (t >= 65) return scheme.tertiary;
  if (t >= 50) return scheme.primary;
  return scheme.secondary;
}

Color batteryColorOf(BuildContext context, double? soc) {
  final scheme = context.colorScheme;
  if (soc == null) return scheme.onSurfaceVariant;
  if (soc <= 15) return scheme.error;
  if (soc <= 30) return scheme.tertiary;
  return scheme.primary;
}

/// Standard prism_ui page scaffold (ScaffoldBar + floating AppBar + TonalButton
/// glass theme) with optional native RefreshScrollView pull-to-refresh.
class MioPageScaffold extends StatefulWidget {
  const MioPageScaffold({
    super.key,
    required this.title,
    required this.store,
    required this.children,
    this.leading,
    this.showLeading = true,
    this.actions = const <IconButtonData>[],
    this.onRefresh,
    this.banner,
    this.bottom = 18,
  });

  final String title;
  final MioStore store;
  final List<Widget> children;
  final Widget? leading;
  final bool showLeading;
  final List<IconButtonData> actions;
  final Future<void> Function()? onRefresh;
  final Widget? banner;
  final double bottom;

  @override
  State<MioPageScaffold> createState() => _MioPageScaffoldState();
}

class _MioPageScaffoldState extends State<MioPageScaffold> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = context.isInCompactSheet;
    final hasLeading = widget.leading != null ||
        (widget.showLeading &&
            (isCompact ||
                ModalRoute.of(context)?.impliesAppBarDismissal == true));
    final compactTitle = isCompact || hasLeading;

    Widget? resolvedLeading = widget.leading;
    if (resolvedLeading == null &&
        !isCompact &&
        ModalRoute.of(context)?.impliesAppBarDismissal == true) {
      resolvedLeading = IconButton(
        onPressed: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).maybePop();
        },
        icon: const GlyphIcon(AppGlyphs.arrowBack),
        tooltip: UiLocalizations.of(context).back,
      );
    }

    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: isCompact,
        listenable: widget.store,
        loading: widget.store.barLoading,
        builder: (_) => TonalButtonTheme(
          glass: LiquidGlassScope.of(context),
          child: AppBar(
            clipBehavior: Clip.none,
            toolbarHeight: isCompact ? sheetToolbarHeight : null,
            centerTitle: compactTitle,
            titleTextStyle: compactTitle
                ? AppTextStyle.headline.of(context)
                : AppTextStyle.pageTitle.of(context),
            leading: resolvedLeading,
            titleSpacing: resolvedLeading == null ? null : 0,
            title: Text(widget.title),
            actions: [for (final d in widget.actions) AppBarActionButton(data: d)],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: widget.onRefresh != null
            ? RefreshScrollView(
                controller: _controller,
                padding: context.listInsets.page(
                  top: context.contentTopPadding,
                  bottom: widget.bottom + context.bottomInset,
                ),
                semanticChildCount: widget.children.length,
                onRefresh: widget.onRefresh,
                onArmed: () => HapticFeedback.selectionClick(),
                refreshing: widget.store.refreshing,
                label: '下拉刷新',
                refreshingLabel: '正在刷新硬件数据…',
                glyph: AppGlyphs.refresh,
                sliver: SliverMainAxisGroup(
                  slivers: <Widget>[
                    if (widget.banner != null)
                      SliverToBoxAdapter(child: widget.banner!),
                    SliverList(
                      delegate: SliverChildListDelegate(
                        widget.children,
                        addAutomaticKeepAlives: true,
                      ),
                    ),
                  ],
                ),
              )
            : SectionsView(
                banner: widget.banner,
                controller: _controller,
                bottom: widget.bottom,
                children: widget.children,
              ),
      ),
    );
  }
}

/// Joins custom cards vertically with 12dp breathing room.
List<Widget> cardColumn(Iterable<Widget> cards, {double gap = 12}) {
  final list = cards.toList(growable: false);
  final out = <Widget>[];
  for (var i = 0; i < list.length; i++) {
    if (i > 0) out.add(SizedBox(height: gap));
    out.add(list[i]);
  }
  return out;
}
/// A rounded Card group matching listGroup corner radius (26) with an optional
/// title header and trailing widget.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.onPressed,
    this.padding,
    this.contextMenuItems,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final VoidCallback? onPressed;
  final EdgeInsets? padding;
  final List<PopupMenuItem>? contextMenuItems;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    Widget card = Card(
      onPressed: onPressed,
      radius: AppCorner.listGroup,
      padding: padding ?? const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null || trailing != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title ?? '',
                      style: AppTextStyle.headline.of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
          child,
        ],
      ),
    );
    if (contextMenuItems != null && contextMenuItems!.isNotEmpty) {
      card = ContextMenuRegion(menuItems: contextMenuItems, child: card);
    }
    return card;
  }
}

/// Big-number dashboard card with optional sparkline and artwork.
class HeroMetricCard extends StatelessWidget {
  const HeroMetricCard({
    super.key,
    required this.title,
    required this.value,
    this.unit,
    this.caption,
    this.glyph,
    this.accent,
    this.chart,
    this.trailing,
    this.onPressed,
    this.contextMenuItems,
    this.footer,
  });

  final String title;
  final String value;
  final String? unit;
  final String? caption;
  final Glyph? glyph;
  final Color? accent;
  final Widget? chart;
  final Widget? trailing;
  final Widget? footer;
  final VoidCallback? onPressed;
  final List<PopupMenuItem>? contextMenuItems;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final color = accent ?? scheme.primary;
    Widget card = Card(
      onPressed: onPressed,
      radius: AppCorner.listGroup,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (glyph != null) ...[
                GlyphIcon(glyph!, size: 19, color: color),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.display
                            .of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: scheme.onSurface),
                      ),
                    ),
                    if (unit != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        unit!,
                        style: AppTextStyle.title3
                            .of(context, emphasized: true)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: 4),
            Text(
              caption!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (chart != null) ...[
            const SizedBox(height: 14),
            chart!,
          ],
          if (footer != null) ...[
            const SizedBox(height: 12),
            footer!,
          ],
        ],
      ),
    );
    if (contextMenuItems != null && contextMenuItems!.isNotEmpty) {
      card = ContextMenuRegion(menuItems: contextMenuItems, child: card);
    }
    return card;
  }
}

/// Small two-column metric card (wrap inside a Row's Expanded).
class MiniStatCard extends StatelessWidget {
  const MiniStatCard({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.caption,
    this.glyph,
    this.accent,
    this.onPressed,
    this.trailing,
  });

  final String label;
  final String value;
  final String? unit;
  final String? caption;
  final Glyph? glyph;
  final Color? accent;
  final VoidCallback? onPressed;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final color = accent ?? scheme.primary;
    return Card(
      onPressed: onPressed,
      radius: AppCorner.listGroup,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (glyph != null) ...[
                GlyphIcon(glyph!, size: 16, color: color),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.title2
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: scheme.onSurface),
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit!,
                  style: AppTextStyle.caption1
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: 3),
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant.opacity80),
            ),
          ],
        ],
      ),
    );
  }
}

/// Live curve card using prism_ui's original LineChart.
class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.title,
    required this.values,
    required this.capacity,
    required this.minScale,
    required this.color,
    this.revision = 0,
    this.valueText,
    this.subtitle,
    this.height = 128,
    this.footer,
  });

  final String title;
  final List<double> values;
  final int capacity;
  final double minScale;
  final Color color;
  final int revision;
  final String? valueText;
  final String? subtitle;
  final double height;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    double? lo;
    double? hi;
    for (final v in values) {
      if (lo == null || v < lo) lo = v;
      if (hi == null || v > hi) hi = v;
    }
    final summary = (lo != null && hi != null)
        ? '最低 ${lo.toStringAsFixed(lo >= 100 ? 0 : 1)} · 峰值 ${hi.toStringAsFixed(hi >= 100 ? 0 : 1)}'
        : subtitle;

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              if (valueText != null)
                Text(
                  valueText!,
                  style: AppTextStyle.title2
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: color),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: height,
            width: double.infinity,
            child: LineChart(
              values: values,
              revision: revision,
              capacity: capacity,
              minScale: minScale > 0 ? minScale : 1,
              color: color,
            ),
          ),
          if (summary != null) ...[
            const SizedBox(height: 8),
            Text(
              summary,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// Pair of mini cards with equal heights and horizontal margins matching list rows.
Widget miniRow(Widget a, Widget b) {
  return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
  );
}

/// Safe non-section row for embedding inside custom Cards (no position needed).
Widget plainRow({
  required BuildContext context,
  required Widget title,
  Widget? subtitle,
  Widget? leading,
  Widget? trailing,
  VoidCallback? onPressed,
  bool useItemIcon = false,
}) {
  final row = ListRow(
    leading: leading,
    useItemIcon: useItemIcon && leading != null,
    title: title,
    subtitle: subtitle,
    trailing: trailing,
    padding: const EdgeInsets.symmetric(vertical: 9),
    minVerticalPadding: 8,
  );
  if (onPressed == null) return row;
  return PressSurface(
    fill: Colors.transparent,
    shape: AppShape.all(AppCorner.md),
    onPressed: onPressed,
    child: row,
  );
}

/// Subtle status capsule using TonalChip.
Widget statusPill(BuildContext context, String text, Color color) {
  return TonalChip(
    label: text,
    color: color.opacity15,
    foregroundColor: color,
  );
}

/// Character artwork accent (disabled by prefs.showArtwork).
Widget mioArt(String asset, {double size = 88, bool enabled = true}) {
  if (!enabled) return const SizedBox.shrink();
  return Image.asset(
    'assets/art/$asset',
    width: size,
    height: size,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => Image.asset(
      'packages/mio_ui/assets/art/$asset',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    ),
  );
}