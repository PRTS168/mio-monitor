import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/builder.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/item_position.dart';
import 'package:prism_ui/list.dart';
import 'package:prism_ui/pinned_header.dart';
import 'package:prism_ui/prism_list.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/theme_data.dart';

import 'inherited.dart';

/// What an open group keeps clear of the rows beside it.
const collapsibleGroupGap = 12.0;
const _entryIndent = 16.0;

/// The padding of an entry in a [SliverCollapsibleGroups], which sets it in
/// from the header it unfolds under.
EdgeInsetsGeometry collapsibleEntryPaddingOf(
  BuildContext context, {
  required bool hasTrailing,
}) {
  final insets = context.listInsets;
  return EdgeInsetsDirectional.only(
    start: insets.leading + _entryIndent,
    end: hasTrailing ? insets.trailing : insets.leading,
  );
}

class CollapsibleGroup {
  /// Keeps whether the group is open while the groups around it change.
  final Object key;
  final String label;

  /// What the header ends in, such as a count or what is picked in the group.
  final String value;
  final int itemCount;

  /// Holds until the user opens or folds the group.
  final bool initiallyOpen;

  /// Attached while the group is open and at rest.
  final ListController? listController;

  const CollapsibleGroup({
    required this.key,
    required this.label,
    required this.value,
    required this.itemCount,
    this.initiallyOpen = false,
    this.listController,
  });
}

/// The groups the user opened and folded. Held by the page, so that a list
/// taken down for a search comes back as it was.
class CollapsibleGroupsMemory {
  final _open = <Object, bool>{};

  bool isOpen(CollapsibleGroup group) =>
      _open[group.key] ?? group.initiallyOpen;
}

/// A run of rows that each unfold a group's entries. An open group stands
/// apart from the run as a card of its own, its header pinned over its
/// entries, as [UnfoldMotion] moves them.
///
/// Builds only the entries in view but a sliver per group, so it suits a
/// page's few categories. The header pins under a pinned sliver before it.
class SliverCollapsibleGroups extends StatefulWidget {
  final List<CollapsibleGroup> groups;
  final Widget Function(BuildContext context, int group, int index) itemBuilder;
  final CollapsibleGroupsMemory memory;

  const SliverCollapsibleGroups({
    super.key,
    required this.groups,
    required this.itemBuilder,
    required this.memory,
  });

  @override
  State<SliverCollapsibleGroups> createState() =>
      _SliverCollapsibleGroupsState();
}

class _SliverCollapsibleGroupsState extends State<SliverCollapsibleGroups>
    with TickerProviderStateMixin {
  /// Held only while their groups move.
  final _motions = <Object, AnimationController>{};

  /// Keys the entries the unfolding shows, so they move between it and the
  /// settled list without being built again at either end of the motion.
  final _entryKeys = <Object, List<GlobalKey>>{};

  /// How far each open group has scrolled under its pinned header.
  final _under = <Object, double>{};

  /// The gap last left before each group folding from its pinned header.
  final _pinnedGaps = <Object, double>{};

  void _dropMotion(Object key, {required bool open}) {
    if (!open) {
      _entryKeys.remove(key);
    }
    _pinnedGaps.remove(key);
    _motions.remove(key)?.dispose();
  }

  void _settle(Object key, AnimationStatus status) {
    if (status.isAnimating || !_motions.containsKey(key)) {
      return;
    }
    setState(() => _dropMotion(key, open: status.isCompleted));
  }

  /// The gap closes above the header, which would draw it under the bar.
  void _holdPinned(Object key) {
    final last = _pinnedGaps[key];
    if (last == null) {
      return;
    }
    final gap = _distanceBefore(_indexOf(key));
    Scrollable.of(context).position.correctBy(gap - last);
    _pinnedGaps[key] = gap;
  }

  int _indexOf(Object key) =>
      widget.groups.indexWhere((group) => group.key == key);

  void _toggle(Object key) {
    final index = _indexOf(key);
    final open = !widget.memory.isOpen(widget.groups[index]);
    final under = _under[key] ?? 0;
    if (!open && under > 0) {
      final position = Scrollable.of(context).position;
      position.jumpTo(
        math.max(position.minScrollExtent, position.pixels - under),
      );
      _pinnedGaps[key] = _distanceBefore(index);
    }
    setState(() => widget.memory._open[key] = open);
    if (context.disableAnimations) {
      _holdPinned(key);
      _dropMotion(key, open: open);
      return;
    }
    final motion = _motions[key] ??=
        AnimationController(vsync: this, value: open ? 0 : 1)
          ..addListener(() => _holdPinned(key))
          ..addStatusListener((status) => _settle(key, status));
    UnfoldMotion.run(motion, open: open);
  }

  @override
  void didUpdateWidget(SliverCollapsibleGroups oldWidget) {
    super.didUpdateWidget(oldWidget);
    final keys = {for (final group in widget.groups) group.key};
    for (final key in {..._entryKeys.keys, ..._motions.keys}) {
      if (!keys.contains(key)) {
        _dropMotion(key, open: false);
      }
    }
  }

  @override
  void dispose() {
    for (final motion in _motions.values) {
      motion.dispose();
    }
    super.dispose();
  }

  double _unfoldOf(int index) {
    if (index < 0 || index >= widget.groups.length) {
      return 0;
    }
    final group = widget.groups[index];
    return _motions[group.key]?.value ?? (widget.memory.isOpen(group) ? 1 : 0);
  }

  /// How far the group stands apart from the one before it, from 0 to 1.
  double _apartBefore(int index) => index == 0 || index == widget.groups.length
      ? 1
      : math.max(_unfoldOf(index - 1), _unfoldOf(index));

  Listenable _motionsOf(Iterable<int> indexes) => Listenable.merge([
    for (final index in indexes)
      if (index >= 0 && index < widget.groups.length)
        ?_motions[widget.groups[index].key],
  ]);

  Widget _buildGap(int index) => AnimatedBuilder(
    animation: _motionsOf([index - 1, index]),
    builder: (_, _) =>
        SliverToBoxAdapter(child: SizedBox(height: _gapBefore(index))),
  );

  /// What shows between the group and the one before it. A folded row keeps the
  /// segment gap under itself until this opens and makes it the run's end.
  double _distanceBefore(int index) {
    final folded = _unfoldOf(index - 1) == 0;
    final closed = folded ? listSegmentGapOf(context) : 0.0;
    return closed + (collapsibleGroupGap - closed) * _apartBefore(index);
  }

  double _gapBefore(int index) =>
      _apartBefore(index) == 0 ? 0 : _distanceBefore(index);

  Widget _buildHeaderRow(int index, Widget row, double floating) =>
      AnimatedBuilder(
        animation: _motionsOf([index - 1, index, index + 1]),
        builder: (_, child) {
          final top = _apartBefore(index);
          final open = _unfoldOf(index) > 0;
          final bottom = open ? floating : _apartBefore(index + 1);
          return ItemPositionProvider(
            position: switch ((top > 0, bottom > 0 && !open)) {
              (true, true) => ItemPosition.startAndEnd,
              (true, false) => ItemPosition.start,
              (false, true) => ItemPosition.end,
              (false, false) => ItemPosition.middle,
            },
            child: ItemCornersProvider(top: top, bottom: bottom, child: child!),
          );
        },
        child: row,
      );

  Widget _buildHeader(int index) {
    final group = widget.groups[index];
    final motion = _motions[group.key];
    final open = widget.memory.isOpen(group);
    final unfold =
        motion ?? (open ? kAlwaysCompleteAnimation : kAlwaysDismissedAnimation);
    return _PinnedGroupHeader(
      rowsUnder: open && motion == null,
      onUnder: (under) => _under[group.key] = under,
      builder: (floating) => _buildHeaderRow(
        index,
        MemoBuilder(
          inputs: [group.label, group.value, open, unfold, floating > 0],
          builder: (_) => _GroupRow(
            label: group.label,
            value: group.value,
            open: open,
            unfold: unfold,
            separated: floating == 0,
            onPressed: () => _toggle(group.key),
          ),
        ),
        floating,
      ),
    );
  }

  Widget _buildEntry(BuildContext context, int group, int index) {
    final CollapsibleGroup(:key, :itemCount) = widget.groups[group];
    final keys = _entryKeys[key];
    return ItemPositionProvider(
      key: keys != null && index < keys.length ? keys[index] : null,
      position: index == itemCount - 1 ? ItemPosition.end : ItemPosition.middle,
      child: widget.itemBuilder(context, group, index),
    );
  }

  /// An entry is at least [kMinInteractiveDimension] tall, so the unfolding
  /// fills the screen whatever lies past it. It moves as one block, its bottom
  /// showing first, as [UnfoldMotion] has it.
  Widget _buildEntries(int index) {
    final group = widget.groups[index];
    final motion = _motions[group.key];
    if (motion == null && !widget.memory.isOpen(group)) {
      return const SliverToBoxAdapter();
    }
    final unfolding = math.min(
      group.itemCount,
      MediaQuery.sizeOf(context).height ~/ kMinInteractiveDimension + 1,
    );
    final keys = _entryKeys[group.key] ??= [];
    while (keys.length < unfolding) {
      keys.add(GlobalKey());
    }
    if (motion == null) {
      return SliverPrismList(
        listController: group.listController,
        itemCount: group.itemCount,
        itemBuilder: (context, item) => _buildEntry(context, index, item),
      );
    }
    return SliverToBoxAdapter(
      child: SizeTransition(
        sizeFactor: motion,
        alignment: Alignment.bottomCenter,
        child: RepaintBoundary(
          child: Column(
            children: [
              for (var item = 0; item < unfolding; item++)
                _buildEntry(context, index, item),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      for (final (index, group) in widget.groups.indexed) ...[
        if (index > 0) _buildGap(index),
        SliverMainAxisGroup(
          key: ValueKey(group.key),
          slivers: [_buildHeader(index), _buildEntries(index)],
        ),
      ],
    ],
  );
}

/// A header that [builder] draws as lifted as its rows have gone under it.
class _PinnedGroupHeader extends StatelessWidget {
  final bool rowsUnder;
  final ValueChanged<double> onUnder;
  final Widget Function(double floating) builder;

  const _PinnedGroupHeader({
    required this.rowsUnder,
    required this.onUnder,
    required this.builder,
  });

  Widget _buildFloating(BuildContext context, double floating, double above) {
    final colorScheme = context.colorScheme;
    final level = floating > 0
        ? SurfaceLevel.floatingOf(colorScheme)
        : context.raisedSurfaceLevel;
    return RepaintBoundary(
      child: PinnedHeaderCover(
        above: above,
        depth: floating > 0 ? AppCorner.listGroup : 0,
        child: Stack(
          children: [
            Positioned.fill(
              bottom: listSegmentGapOf(context),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: AppShape.all(AppCorner.listGroup),
                  shadows: floating > 0
                      ? pinnedHeaderShadows(colorScheme, floating)
                      : null,
                ),
              ),
            ),
            SurfaceScope(
              // A row fills one level above its scope.
              level: SurfaceLevel.values[level.index - 1],
              child: builder(floating),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    (double, double)? built;
    Widget? header;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final under = rowsUnder
            ? math.max(0.0, constraints.scrollOffset + constraints.overlap)
            : 0.0;
        onUnder(under);
        final state = (
          pinnedHeaderLift(under),
          under > 0 ? constraints.overlap : 0.0,
        );
        if (state != built) {
          built = state;
          header = PinnedHeaderSliver(
            child: _buildFloating(context, state.$1, state.$2),
          );
        }
        return header!;
      },
    );
  }
}

class _GroupRow extends StatelessWidget {
  final String label;
  final String value;
  final bool open;
  final Animation<double> unfold;
  final bool separated;
  final VoidCallback onPressed;

  const _GroupRow({
    required this.label,
    required this.value,
    required this.open,
    required this.unfold,
    required this.separated,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      expanded: open,
      child: DecorationListItem(
        separated: separated,
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.listValueStyle,
              ),
            ),
            RotationTransition(
              turns: unfold.drive(UnfoldMotion.chevronTurns),
              child: GlyphIcon(
                Glyphs.chevronDown,
                size: 20,
                color: context.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        onPressed: onPressed,
      ),
    ),
  );
}

/// How a group's entries unfold from under its header and fold back, as
/// iOS 27's outline list (`UICellAccessory.outlineDisclosure`) moves them.
///
/// The entries move as one block from behind the header, clipped at its
/// bottom edge, so the block's bottom shows first; they neither fade nor
/// stagger. What follows the group moves with the block's bottom, and the
/// chevron turns from pointing at the label to pointing down.
abstract final class UnfoldMotion {
  /// UIKit's spring for the outline, read from its `CASpringAnimation`s:
  /// critically damped, a 0.25 s response.
  static const spring = SpringDescription(
    mass: 1,
    stiffness: 631.65,
    damping: 50.27,
  );

  /// Ends the motion where UIKit's animation ends, 0.367 s from rest.
  static const _tolerance = Tolerance(distance: 1e-3, velocity: 0.03);

  static final chevronTurns = Tween<double>(begin: -0.25, end: 0);

  /// Moves [controller] toward [open] from where it stands and as fast as it
  /// moves, so a tap during the motion turns it around without a jolt.
  ///
  /// When [animate] is false, sets [controller.value] directly; landing on a
  /// fresh controller's initial `dismissed` status does not notify status
  /// listeners, so callers must not rely on status callbacks to rebuild.
  static void run(
    AnimationController controller, {
    required bool open,
    bool animate = true,
  }) {
    final target = open ? 1.0 : 0.0;
    if (!animate) {
      controller.value = target;
      return;
    }
    if (!controller.isAnimating && controller.value == target) {
      return;
    }
    final simulation = SpringSimulation(
      spring,
      controller.value,
      target,
      controller.velocity,
      snapToEnd: true,
      tolerance: _tolerance,
    );
    open
        ? controller.animateWith(simulation)
        : controller.animateBackWith(simulation);
  }
}
