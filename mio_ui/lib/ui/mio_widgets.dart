import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import 'icons/app_glyphs.dart';
import 'mio_haptics.dart';
import 'mio_ambient_background.dart';

/// Fixed-height wrapper around original prism_ui LineChart.
///
/// [revision] must be the store's monotonically increasing `frameTick`:
/// prism_ui's LineChart treats it as "number of samples appended so far" and
/// ignores a revision identical to the previous one, so passing
/// `values.length` (constant once the ring buffer is full) froze every curve.
Widget mioSparkline({
  required List<double> values,
  required Color color,
  double minScale = 100,
  int capacity = 120,
  double height = 110,
  int revision = 0,
}) {
  return SizedBox(
    height: height,
    width: double.infinity,
    child: LineChart(
      values: values,
      revision: revision,
      capacity: math.max(capacity, values.length + 1),
      minScale: minScale,
      color: color,
    ),
  );
}

String fmtNum(double? v, [int digits = 1, String fallback = '—']) {
  if (v == null || v.isNaN || v.isInfinite) return fallback;
  return v.toStringAsFixed(digits);
}

/// A complete history snapshot is not an appended telemetry sample. Changing
/// its stable signature resets prism_ui's series; unchanged snapshots retain
/// their painter even while the live frame revision advances.
class MioSnapshotChart extends StatelessWidget {
  const MioSnapshotChart({
    super.key,
    required this.values,
    required this.signature,
    required this.color,
  });

  final List<double> values;
  final String signature;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 110,
    width: double.infinity,
    child: LineChart(
      key: ValueKey<String>(signature),
      values: values,
      revision: 0,
      capacity: math.max(2, values.length),
      minScale: 100,
      color: color,
    ),
  );
}

Color tempColorOf(BuildContext context, double? t) {
  final scheme = context.colorScheme;
  if (t == null) return scheme.onSurfaceVariant;
  if (t >= 85) return scheme.error;
  if (t >= 65) return scheme.tertiary;
  return scheme.onSurfaceVariant;
}

Color batteryColorOf(BuildContext context, double? soc) {
  final scheme = context.colorScheme;
  if (soc == null) return scheme.onSurfaceVariant;
  if (soc <= 15) return scheme.error;
  if (soc <= 30) return scheme.tertiary;
  return scheme.onSurfaceVariant;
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
    this.useShellTopBar = false,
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

  /// When true, the page is hosted inside a shell that already provides a
  /// PrismScaffold + ScaffoldBar at the top (e.g. the 5 main monitoring tabs),
  /// so this page renders only its scrollable content and inherits the shell's
  /// TopInsetScope / BottomInsetScope.
  final bool useShellTopBar;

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
    final hasLeading =
        widget.leading != null ||
        (widget.showLeading &&
            (isCompact ||
                ModalRoute.of(context)?.impliesAppBarDismissal == true));
    final compactTitle = isCompact || hasLeading;

    Widget? resolvedLeading = widget.leading;
    if (resolvedLeading == null &&
        !isCompact &&
        ModalRoute.of(context)?.impliesAppBarDismissal == true) {
      resolvedLeading = Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.only(
            left: appBarActionInset(context, isCompactBar(context)),
          ),
          child: AppBarActionButton(
            data: IconButtonData(
              glyph: AppGlyphs.arrowBack,
              tooltip: UiLocalizations.of(context).back,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      );
    }

    final children = widget.useShellTopBar
        ? <Widget>[
            for (final child in widget.children)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
          ]
        : widget.children;

    final body = SafeArea(
      top: false,
      bottom: false,
      child: widget.onRefresh != null
          ? RefreshScrollView(
              controller: _controller,
              padding: context.listInsets.page(
                top: context.contentTopPadding,
                bottom: widget.bottom + context.bottomInset,
              ),
              semanticChildCount: children.length,
              onRefresh: () async {
                await widget.onRefresh!();
                if (!mounted) return;
                if (widget.store.bridgeError == null) {
                  MioHaptics.success();
                } else {
                  MioHaptics.warning();
                }
              },
              onArmed: MioHaptics.refresh,
              refreshing: widget.store.refreshing,
              label: '下拉刷新',
              refreshingLabel: '正在刷新…',
              glyph: AppGlyphs.refresh,
              sliver: SliverMainAxisGroup(
                slivers: <Widget>[
                  if (widget.banner != null)
                    SliverToBoxAdapter(child: widget.banner!),
                  SliverList(
                    delegate: SliverChildListDelegate(
                      children,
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
              children: children,
            ),
    );

    if (widget.useShellTopBar) return body;

    final scaffold = PrismScaffold(
      backgroundColor: isCompact ? null : Colors.transparent,
      bar: ScaffoldBar(
        isCompact: false,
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
            actions: [
              for (final d in widget.actions) AppBarActionButton(data: d),
            ],
          ),
        ),
      ),
      body: body,
    );
    return isCompact
        ? scaffold
        : MioAmbientBackground(store: widget.store, child: scaffold);
  }
}

/// [generateAnimatedSection] with automatic stable keys for static rows.
///
/// prism_ui's [AnimatedEntries] places grouped rows by their key: unkeyed rows
/// all share `null` and collapse into one corner slot, breaking the grouped
/// list surface. Static rows get a positional slot key here; dynamic rows must
/// carry their own stable key (monitor devices, agent clients, sensor rows and
/// remote cooling/HAL rows already do).
Widget mioAnimatedSection({
  String? title,
  required List<Widget> items,
  String? footer,
  bool last = false,
}) {
  return generateAnimatedSection(
    title: title,
    footer: footer,
    last: last,
    items: <Widget>[
      for (var i = 0; i < items.length; i++)
        items[i].key == null
            ? KeyedSubtree(
                key: ValueKey<String>('mio_slot_$i'),
                child: items[i],
              )
            : items[i],
    ],
  );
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

/// prism_ui [Card] standing on an original [LiquidGlass] pane.
///
/// Keeps everything the original Card does on top of the glass: PressSurface
/// ink, keyboard focus ring, hover shade and the Android press sparkles
/// ([PressLook.ink]). The pane refracts whatever lies behind the card (page
/// artwork and its scrim) and runs FlClash's iOS-27 press glow in sync with
/// PressSurface's pressed state. Falls back to an opaque Card when glass is
/// turned off at the app level.
class MioGlassCard extends StatefulWidget {
  const MioGlassCard({
    super.key,
    required this.child,
    this.onPressed,
    this.padding,
    this.radius = AppCorner.listGroup,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final EdgeInsets? padding;
  final double radius;

  @override
  State<MioGlassCard> createState() => _MioGlassCardState();
}

class _MioGlassCardState extends State<MioGlassCard> {
  final WidgetStatesController _states = WidgetStatesController();
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _states.addListener(_onStates);
  }

  void _onStates() {
    final pressed = _states.value.contains(WidgetState.pressed);
    if (pressed != _pressed && mounted) setState(() => _pressed = pressed);
  }

  @override
  void didUpdateWidget(covariant MioGlassCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null) _pressed = false;
  }

  @override
  void dispose() {
    _states.removeListener(_onStates);
    _states.dispose();
    super.dispose();
  }

  // Keep FlClash's optical finish, with a lighter tint for a large reading
  // surface. The regular button tint hides too much of the artwork at this size.
  static LiquidGlassStyle _cardStyle(ColorScheme scheme) {
    final regular = LiquidGlassStyle.regular(scheme);
    return regular.copyWith(
      tint: regular.tint.withValues(
        alpha: scheme.brightness == Brightness.dark ? 0.32 : 0.24,
      ),
      refraction: 34,
      bevel: 16,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glass = LiquidGlassScope.of(context);
    final card = Card(
      onPressed: widget.onPressed,
      inert: widget.onPressed == null,
      statesController: _states,
      radius: widget.radius,
      padding: widget.padding,
      fill: glass ? const Color(0x00000000) : null,
      child: widget.child,
    );
    if (!glass) return card;
    return LiquidGlass(
      style: _cardStyle(scheme),
      borderRadius: BorderRadius.circular(widget.radius),
      shadows: dockShadows(scheme),
      pressed: _pressed,
      child: card,
    );
  }
}

/// A rounded Card group matching listGroup corner radius with an optional
/// title header and trailing widget.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.trailing,
    this.onPressed,
    this.padding,
    this.contextMenuItems,
  });

  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final VoidCallback? onPressed;
  final EdgeInsets? padding;
  final List<PopupMenuItem>? contextMenuItems;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    Widget card = MioGlassCard(
      onPressed: onPressed,
      padding: padding ?? const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null || subtitle != null || trailing != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title ?? '',
                          style: AppTextStyle.headline
                              .of(context, emphasized: true)
                              .copyWith(color: scheme.onSurface),
                        ),
                      ),
                      if (trailing != null) trailing!,
                    ],
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: title != null ? 2 : 0),
                      child: Text(
                        subtitle!,
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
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
    final color = accent ?? scheme.onSurfaceVariant;
    Widget card = MioGlassCard(
      onPressed: onPressed,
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
          if (chart != null) ...[const SizedBox(height: 14), chart!],
          if (footer != null) ...[const SizedBox(height: 12), footer!],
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
    final color = accent ?? scheme.onSurfaceVariant;
    return MioGlassCard(
      onPressed: onPressed,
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
          if (footer != null) ...[const SizedBox(height: 10), footer!],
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
  return TonalChip(label: text, color: color.opacity15, foregroundColor: color);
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

// ---------------------------------------------------------------------------
// Shared layout blocks matching the reference branch's screen structure,
// rendered purely with prism_ui + widgets primitives.
// ---------------------------------------------------------------------------

/// In-page header ("页标题 / 副标题") shown as the first item of each main tab.
class PageTitleHeader extends StatelessWidget {
  const PageTitleHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.artAsset,
    this.showArtwork = false,
  });

  final String title;
  final String subtitle;
  final String? artAsset;
  final bool showArtwork;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyle.pageTitle
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurface),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Large numeric metric cell (label on top, big tabular number + unit, sub below).
class MetricCell extends StatelessWidget {
  const MetricCell({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.sub,
    this.color,
    this.valueFontSize = 30,
  });

  final String label;
  final String value;
  final String? unit;
  final String? sub;
  final Color? color;
  final double valueFontSize;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final fg = color ?? scheme.onSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.title1
                    .of(context, emphasized: true)
                    .toTabular
                    .copyWith(color: fg, fontSize: valueFontSize),
              ),
            ),
            if (unit != null && unit!.isNotEmpty) ...[
              const SizedBox(width: 3),
              Text(
                unit!,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
        if (sub != null && sub!.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            sub!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// Labeled progress bar row: [name] — [bar] — [value].
class BarRow extends StatelessWidget {
  const BarRow({
    super.key,
    required this.name,
    required this.frac,
    required this.value,
    required this.color,
    this.nameWidth = 96,
  });

  final String name;
  final double frac;
  final String value;
  final Color color;
  final double nameWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final f = frac.isFinite ? frac.clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        children: [
          SizedBox(
            width: nameWidth,
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurface),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 7,
                color: scheme.onSurface.opacity10,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: f <= 0 ? 0 : f.clamp(0.02, 1.0),
                  child: AnimatedContainer(
                    duration: context.motionDuration(
                      const Duration(milliseconds: 260),
                    ),
                    curve: Curves.easeOut,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            value,
            style: AppTextStyle.caption1
                .of(context, emphasized: true)
                .toTabular
                .copyWith(color: scheme.onSurface),
          ),
        ],
      ),
    );
  }
}

/// Key-value info row (left label, right tabular value + optional unit).
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.color,
  });

  final String label;
  final String value;
  final String? unit;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyle.subheadline
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              unit != null && unit!.isNotEmpty ? '$value $unit' : value,
              textAlign: TextAlign.right,
              style: AppTextStyle.subheadline
                  .of(context, emphasized: true)
                  .toTabular
                  .copyWith(color: color ?? scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

/// Trailing for navigation / choice rows: value text + chevron (matches "进入 ›").
Widget mioChoiceTrailing(BuildContext context, [String text = '进入']) {
  final scheme = context.colorScheme;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (text.isNotEmpty) Text(text, style: context.listValueStyle),
      const SizedBox(width: 2),
      GlyphIcon(
        AppGlyphs.chevronForward,
        size: 14,
        color: scheme.onSurfaceVariant,
      ),
    ],
  );
}

/// Keep normal readings neutral; reserve color for elevated temperatures.
Color mioTempColor(BuildContext context, double? t) {
  if (t == null || !t.isFinite) return context.colorScheme.onSurfaceVariant;
  if (t >= 42) return const Color(0xFFE5484D);
  if (t >= 36) return const Color(0xFFE8930C);
  return context.colorScheme.onSurfaceVariant;
}

/// Cluster role color shared by core bars, multi-line chart and legend.
Color mioRoleColor(
  BuildContext context,
  String? role, {
  int fallbackIndex = 0,
}) {
  final r = (role ?? '').toUpperCase();
  if (r.contains('PRIME') ||
      r.contains('TERIARY') ||
      r.contains('TERTIARY') ||
      r == '2') {
    return const Color(0xFF8B5CF6);
  }
  if (r.contains('PERF') || r.contains('PRIMARY') || r == '1') {
    return context.colorScheme.primary;
  }
  if (r.contains('BAL') || r.contains('SECONDARY')) {
    return const Color(0xFF0EA5E9);
  }
  if (r.contains('EFF') || r.contains('GREEN')) {
    return const Color(0xFF16A34A);
  }
  const palette = <Color>[
    Color(0xFF16A34A),
    Color(0xFF2B6CB0),
    Color(0xFF8B5CF6),
    Color(0xFFE8930C),
  ];
  return palette[fallbackIndex % palette.length];
}

String mioThermalStatusText(dynamic raw) {
  switch (asInt(raw)) {
    case 0:
      return '正常';
    case 1:
      return '轻度';
    case 2:
      return '中度';
    case 3:
      return '重度';
    case 4:
      return '临界';
    case 5:
      return '紧急';
    case 6:
      return '关机保护';
    default:
      return '未提供';
  }
}

String mioCoolingZh(String raw) {
  if (raw.contains('cpufreq')) return 'CPU 限频 ($raw)';
  if (raw.contains('devfreq') || raw.contains('gpu')) return 'GPU 限频 ($raw)';
  if (raw.contains('lcd') || raw.contains('bright')) return '屏幕亮度限制';
  if (raw.contains('modem')) return '基带限流';
  if (raw.contains('camera')) return '相机温控';
  if (raw.contains('charger') || raw.contains('bcl')) return '充电电流限制';
  if (raw.contains('thermal'))
    return raw.replaceAll('thermal-', '').replaceAll('-', ' ');
  return raw;
}

/// Thermal zone name → readable Chinese label (ported 1:1 from the reference
/// branch `ThermalLabels.kt` `zoneNameZh`; unknown vendor names stay verbatim).
String mioZoneNameZh(String raw) {
  final n = raw.trim();
  final lower = n.toLowerCase();
  const pairs = <List<String>>[
    <String>['cpuss', 'CPU'],
    <String>['cpu', 'CPU'],
    <String>['gpuss', 'GPU'],
    <String>['gpu', 'GPU'],
    <String>['nsphvx', 'NPU'],
    <String>['nsphmx', 'NPU'],
    <String>['nsp', 'NPU'],
    <String>['ddr', '内存'],
    <String>['video', '多媒体'],
    <String>['aoss', '应用子系统'],
    <String>['mdmss', '基带'],
    <String>['modem', '基带'],
    <String>['camera', '相机'],
    <String>['quiet', '静默温区'],
    <String>['tz_game_shell', '游戏外壳'],
    <String>['tz_shell', '外壳'],
    <String>['skin', '外壳'],
    <String>['sub_board', '副板'],
    <String>['usb', '充电口'],
    <String>['tof', 'ToF 相机'],
    <String>['wlan', 'Wi-Fi'],
    <String>['ltepa', '4G 射频'],
    <String>['nrpa', '5G 射频'],
    <String>['pa', '射频'],
    <String>['mmw', '毫米波'],
    <String>['sdr', '软件无线电'],
    <String>['bq_bms', '电量计'],
    <String>['fg_', '电量计'],
    <String>['chg_ic', '充电 IC'],
    <String>['bat_btb', '电池 BTB'],
    <String>['battery', '电池'],
    <String>['wireless', '无线充电'],
    <String>['vir_tbatwls', '无线充电电池'],
    <String>['vir_tbat', '虚拟电池'],
    <String>['vir_amb', '虚拟环境'],
    <String>['pm', '电源芯片'],
  ];
  String? zh;
  var rest = '';
  for (final p in pairs) {
    if (lower.startsWith(p[0])) {
      zh = p[1];
      rest = n.substring(p[0].length);
      break;
    }
  }
  if (zh == null) return raw;
  final suffix = rest
      .replaceFirst('-', ' ')
      .replaceAll('_', ' ')
      .replaceAll(
        RegExp(r'(therm|temperature|sensor|ntc|tz|temp)', caseSensitive: false),
        '',
      )
      .trim();
  return suffix.isEmpty ? zh : '$zh $suffix';
}

/// Reference-branch groupThermalZones order: CPU → GPU → NPU/内存/多媒体 →
/// 射频/充电/外壳 → 其他.
String mioZoneGroupOf(String name) {
  final n = name.trim().toLowerCase();
  bool sw(List<String> p) => p.any(n.startsWith);
  if (sw(const ['cpuss', 'cpu'])) return 'CPU';
  if (sw(const ['gpuss', 'gpu'])) return 'GPU';
  if (sw(const ['nsp', 'ddr', 'video', 'npu']) ||
      n.contains('内存') ||
      n.contains('多媒体')) {
    return 'NPU / 内存 / 多媒体';
  }
  const board = <String>[
    'pa',
    'ltepa',
    'nrpa',
    'pm',
    'battery',
    'skin',
    'usb',
    'tof',
    'wlan',
    'quiet',
    'chg',
    'bat_btb',
    'tz_shell',
    'wireless',
    'bq_bms',
    'sub_board',
    '电池',
    '外壳',
    '充电',
    '射频',
    '电源',
    '基带',
    '相机',
    '副板',
    '电量计',
  ];
  if (board.any(n.contains)) return '射频 / 充电 / 外壳';
  return '其他';
}

/// Lightweight multi-series sparkline drawn with pure Canvas (no Material).
class MultiLineChart extends StatelessWidget {
  const MultiLineChart({
    super.key,
    required this.series,
    required this.colors,
    this.height = 64,
  });

  final List<List<double>> series;
  final List<Color> colors;
  final double height;

  @override
  Widget build(BuildContext context) {
    final grid = context.colorScheme.onSurface.opacity10;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(painter: _MultiLinePainter(series, colors, grid)),
    );
  }
}

class _MultiLinePainter extends CustomPainter {
  _MultiLinePainter(this.series, this.colors, this.gridColor);

  final List<List<double>> series;
  final List<Color> colors;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final f in <double>[0.0, 0.5, 1.0]) {
      final y = (size.height * f) - (f == 1 ? 0.5 : (f == 0 ? 0 : 0));
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    var maxV = 1.0;
    for (final s in series) {
      for (final v in s) {
        if (v > maxV) maxV = v;
      }
    }
    maxV *= 1.08;
    for (var k = 0; k < series.length; k++) {
      final s = series[k];
      if (s.length < 2) continue;
      final paint = Paint()
        ..color = k < colors.length ? colors[k] : const Color(0xFF2B6CB0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;
      final path = Path();
      final len = s.length;
      for (var i = 0; i < len; i++) {
        final x = size.width * i / (60 - 1).clamp(1, 10000);
        final xx = len == 60 ? x : (size.width * i / (len - 1));
        final y =
            size.height -
            (s[i].clamp(0.0, maxV) / maxV) * (size.height - 2) -
            1;
        if (i == 0) {
          path.moveTo(xx, y);
        } else {
          path.lineTo(xx, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_MultiLinePainter old) =>
      old.series != series || old.colors != colors;
}

/// Simple circular gauge ring painted on Canvas.
class GaugeRing extends StatelessWidget {
  const GaugeRing({
    super.key,
    required this.fraction,
    required this.centerText,
    required this.color,
    this.size = 92,
    this.unit = '%',
  });

  final double? fraction;
  final String centerText;
  final Color color;
  final double size;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final track = context.colorScheme.onSurface.opacity12;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(fraction?.clamp(0.0, 1.0), color, track),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerText,
                style: AppTextStyle.title2
                    .of(context, emphasized: true)
                    .toTabular
                    .copyWith(color: color),
              ),
              Text(
                unit,
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.frac, this.color, this.track);

  final double? frac;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.09;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;
    final bg = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, bg);
    final f = frac;
    if (f != null && f > 0) {
      final fg = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * f,
        false,
        fg,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.frac != frac || old.color != color || old.track != track;
}

/// Small tinted tag badge (e.g. R / S / 免提权 / 正常).
class TagBadge extends StatelessWidget {
  const TagBadge({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(color: color.opacity15, shape: AppShape.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Text(
          label,
          style: AppTextStyle.caption2
              .of(context, emphasized: true)
              .copyWith(color: color),
        ),
      ),
    );
  }
}

/// Card header row: leading title, optional trailing badge / note / action link.
class CardHeadRow extends StatelessWidget {
  const CardHeadRow({
    super.key,
    required this.title,
    this.badge,
    this.badgeColor,
    this.note,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? badge;
  final Color? badgeColor;
  final String? note;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.headline
                  .of(context, emphasized: true)
                  .copyWith(color: scheme.onSurface),
            ),
          ),
          if (badge != null && badge!.isNotEmpty) ...[
            TagBadge(
              label: badge!,
              color: badgeColor ?? scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
          ],
          if (actionLabel != null)
            PressSurface(
              fill: Colors.transparent,
              shape: AppShape.all(12),
              onPressed: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: AppTextStyle.caption1
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    GlyphIcon(
                      AppGlyphs.chevronForward,
                      size: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            )
          else if (note != null)
            Flexible(
              child: Text(
                note!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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

/// Expand/collapse driven by prism_ui's UIKit [UnfoldMotion] spring (zero custom curves).
class MioUnfold extends StatefulWidget {
  const MioUnfold({super.key, required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  State<MioUnfold> createState() => _MioUnfoldState();
}

class _MioUnfoldState extends State<MioUnfold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    value: widget.open ? 1.0 : 0.0,
  );
  bool _childVisible = true;

  @override
  void initState() {
    super.initState();
    _childVisible = widget.open || _motion.value > 0;
    _motion.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_childVisible && mounted) {
      setState(() => _childVisible = true);
    }
  }

  @override
  void didUpdateWidget(covariant MioUnfold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) {
      if (widget.open && !_childVisible) {
        _childVisible = true;
      }
      final animate = !context.disableAnimations;
      if (!animate && !widget.open) {
        _childVisible = false;
      }
      UnfoldMotion.run(_motion, open: widget.open, animate: animate);
      if (widget.open) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        final show = _childVisible || _motion.value > 0;
        if (!show) return const SizedBox.shrink();
        if (_motion.status != AnimationStatus.forward &&
            _motion.status != AnimationStatus.reverse &&
            _motion.value < 0.01 &&
            !widget.open) {
          return const SizedBox.shrink();
        }
        return SizeTransition(
          sizeFactor: _motion,
          alignment: Alignment.topCenter,
          child: FadeTransition(
            opacity: CurvedAnimation(
              parent: _motion,
              curve: const Interval(0.35, 1.0),
            ),
            child: widget.child,
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }
}
