import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/card_surface.dart';
import 'package:prism_ui/common_button.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/l10n.dart';
import 'package:prism_ui/motion.dart';
import 'package:prism_ui/shape.dart';

import 'focus.dart';
import 'package:prism_ui/theme_data.dart';

const _directDragKinds = {PointerDeviceKind.mouse, PointerDeviceKind.trackpad};

/// A mouse drags on the vertical axis alone, which leaves a sideways drag to a
/// switch in the row and beats a mouse drag's scroll by being nearer the pointer.
class ReorderDragStartListener extends StatelessWidget {
  const ReorderDragStartListener({
    super.key,
    required this.index,
    this.enabled = true,
    required this.child,
  });

  final int index;
  final bool enabled;
  final Widget child;

  void _handlePointerDown(BuildContext context, PointerDownEvent event) {
    final recognizer = _directDragKinds.contains(event.kind)
        ? VerticalMultiDragGestureRecognizer(debugOwner: this)
        : DelayedMultiDragGestureRecognizer(debugOwner: this);
    SliverReorderableList.maybeOf(context)?.startItemDragReorder(
      index: index,
      event: event,
      recognizer: recognizer
        ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: enabled
          ? (event) => _handlePointerDown(context, event)
          : null,
      child: child,
    );
  }
}

/// The sort mode a page's scaffold keeps for its body, or a section keeps
/// for its own rows.
class SortModeScope extends InheritedWidget {
  const SortModeScope({super.key, required this.sorting, required super.child});

  final bool sorting;

  static SortModeScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SortModeScope>();

  @override
  bool updateShouldNotify(SortModeScope oldWidget) =>
      sorting != oldWidget.sorting;
}

typedef SortableItemData = ({int index, bool sorting});

/// While the [SortModeScope] above sorts, [DecorationListItem] and
/// [ContextMenuRegion] below give up their taps and menus, and the trailing
/// turns into a [SortHandle].
class SortableItem extends StatelessWidget {
  const SortableItem({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static SortableItemData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SortableItemScope>()?.data;

  static bool isSorting(BuildContext context) =>
      maybeOf(context)?.sorting ?? false;

  @override
  Widget build(BuildContext context) {
    final sorting = SortModeScope.maybeOf(context)?.sorting ?? false;
    return _SortableItemScope(
      data: (index: index, sorting: sorting),
      child: ReorderDragStartListener(
        index: index,
        enabled: sorting,
        child: child,
      ),
    );
  }
}

class _SortableItemScope extends InheritedWidget {
  const _SortableItemScope({required this.data, required super.child});

  final SortableItemData data;

  @override
  bool updateShouldNotify(_SortableItemScope oldWidget) =>
      data != oldWidget.data;
}

/// Marks a row whose tap opens a page, sized like the handle that replaces it
/// in sort mode so the two share a center.
class DisclosureIndicator extends StatelessWidget {
  const DisclosureIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: kMinInteractiveDimension,
      child: Center(child: GlyphIcon(Glyphs.chevronForward)),
    );
  }
}

/// The trailing button of a row whose tap does something else, held to the
/// [DisclosureIndicator]'s box so its glyph stays on the column.
class DetailButton extends StatelessWidget {
  const DetailButton({
    super.key,
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
  });

  final Glyph glyph;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: kMinInteractiveDimension,
      child: Center(
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: GlyphIcon(glyph),
        ),
      ),
    );
  }
}

/// Its row drags; with focus, a select key lifts the row and the up and down
/// keys move it, so a remote or a keyboard can sort without a pointer.
class SortHandle extends StatefulWidget {
  const SortHandle({super.key, required this.index});

  final int index;

  @override
  State<SortHandle> createState() => _SortHandleState();
}

class _SortHandleState extends State<SortHandle> {
  var _focused = false;
  var _lifted = false;

  @override
  void didUpdateWidget(SortHandle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index || !_focused) {
      return;
    }
    final policy = widget.index > oldWidget.index
        ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
        : ScrollPositionAlignmentPolicy.keepVisibleAtStart;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: policy,
          duration: context.motionDuration(kThemeAnimationDuration),
        );
      }
    });
  }

  void _handleFocusChange(bool focused) {
    setState(() {
      _focused = focused;
      _lifted = _lifted && focused;
    });
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (remoteSelectKeys.contains(key) || key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        setState(() {
          _lifted = !_lifted;
        });
      }
      return KeyEventResult.handled;
    }
    if (!_lifted || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      setState(() {
        _lifted = false;
      });
      return KeyEventResult.handled;
    }
    final offset = switch (key) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowRight => 0,
      _ => null,
    };
    if (offset == null) {
      return KeyEventResult.ignored;
    }
    final list = SliverReorderableList.maybeOf(context)?.widget;
    final target = widget.index + offset;
    if (offset != 0 && list != null && target >= 0 && target < list.itemCount) {
      list.onReorderItem?.call(widget.index, target);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    const dimension = kMinInteractiveDimension;
    return Semantics(
      button: true,
      label: UiLocalizations.of(context).sort,
      child: Focus(
        onFocusChange: _handleFocusChange,
        onKeyEvent: _handleKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: ColoredBox(
            color: Colors.transparent,
            child: SizedBox.square(
              dimension: dimension,
              child: Center(
                child: AnimatedContainer(
                  duration: context.motionDuration(kThemeAnimationDuration),
                  width: dimension - 8,
                  height: dimension - 8,
                  decoration: ShapeDecoration(
                    shape: AppShape.circle,
                    color: colorScheme.onSurface.withValues(
                      alpha: _lifted
                          ? 0.16
                          : _focused
                          ? 0.12
                          : 0,
                    ),
                  ),
                  child: Center(
                    child: GlyphIcon(
                      Glyphs.dragHandle,
                      color: _lifted ? colorScheme.primary : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _enterDuration = Duration(milliseconds: 650);
const _exitDuration = Duration(milliseconds: 420);

final _handleSpring = SpringCurve(
  SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 350),
    bounce: 0.55,
  ),
  seconds: 0.65,
);

typedef _SlotPose = ({double width, double handle, double trailing});

const _SlotPose _restPose = (width: 0, handle: 0, trailing: 1);
const _SlotPose _sortingPose = (width: 1, handle: 1, trailing: 0);

/// Runs from [from], so a toggle midway carries on from what is shown.
class _SlotMotion extends Animatable<_SlotPose> {
  const _SlotMotion(this.from, {required this.sorting});

  static const _enterWidth = Interval(0, 0.5, curve: Curves.easeOutCubic);
  static const _enterTrailing = Interval(0, 0.2, curve: Curves.easeIn);
  static const _exitWidth = Interval(0.2, 0.8, curve: Curves.easeInOutCubic);
  static const _exitHandle = FlippedCurve(
    Interval(0.55, 1, curve: Curves.easeOut),
  );
  static const _exitTrailing = Interval(0.4, 1, curve: Curves.easeOutBack);

  final _SlotPose from;
  final bool sorting;

  @override
  _SlotPose transform(double t) {
    final to = sorting ? _sortingPose : _restPose;
    final width = sorting ? _enterWidth : _exitWidth;
    final handle = sorting ? _handleSpring : _exitHandle;
    final trailing = sorting ? _enterTrailing : _exitTrailing;
    return (
      width: lerpDouble(from.width, to.width, width.transform(t))!,
      handle: lerpDouble(from.handle, to.handle, handle.transform(t))!,
      trailing: lerpDouble(from.trailing, to.trailing, trailing.transform(t))!,
    );
  }
}

/// The handle springs in from past the card's trailing edge, clipped there only
/// while it crosses, since a card clipping its rows would on every scroll frame.
/// Meanwhile the trailing it replaces shrinks away and the title gives up the
/// width; leaving, the handle slides back out before the trailing pops back.
/// Only a change of width relayouts the row: the motion itself is painted,
/// since a rebuild here would relayout the row from its [LayoutBuilder] and a
/// fade would put it on a layer of its own.
class SortableTrailing extends StatefulWidget {
  const SortableTrailing({super.key, required this.item, this.child});

  final SortableItemData item;
  final Widget? child;

  @override
  State<SortableTrailing> createState() => _SortableTrailingState();
}

class _SortableTrailingState extends State<SortableTrailing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
  )..addStatusListener(_handleStatus);
  late var _pose = _poseFrom(_restPose);

  Animation<_SlotPose> _poseFrom(_SlotPose from) =>
      _controller.drive(_SlotMotion(from, sorting: widget.item.sorting));

  @override
  void didUpdateWidget(SortableTrailing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.sorting == widget.item.sorting) {
      return;
    }
    _pose = _poseFrom(_pose.value);
    _controller
      ..duration = context.motionDuration(
        widget.item.sorting ? _enterDuration : _exitDuration,
      )
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleStatus(AnimationStatus status) {
    if (status.isCompleted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final sorting = widget.item.sorting;
    return RepaintBoundary(
      child: _SortableSlot(
        pose: _pose,
        sorting: sorting,
        children: [
          ExcludeSemantics(
            excluding: sorting,
            child: ExcludeFocus(
              excluding: sorting,
              child: widget.child ?? const SizedBox.shrink(),
            ),
          ),
          if (sorting || _controller.isAnimating)
            SortHandle(index: widget.item.index),
        ],
      ),
    );
  }
}

class _SortableSlot extends MultiChildRenderObjectWidget {
  const _SortableSlot({
    required this.pose,
    required this.sorting,
    super.children,
  });

  final Animation<_SlotPose> pose;
  final bool sorting;

  @override
  _RenderSortableSlot createRenderObject(BuildContext context) =>
      _RenderSortableSlot(
        pose: pose,
        sorting: sorting,
        textDirection: Directionality.of(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSortableSlot renderObject,
  ) {
    renderObject
      ..pose = pose
      ..sorting = sorting
      ..textDirection = Directionality.of(context);
  }
}

class _SlotParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderSortableSlot extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SlotParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SlotParentData> {
  _RenderSortableSlot({
    required Animation<_SlotPose> pose,
    required bool sorting,
    required TextDirection textDirection,
  }) : _pose = pose,
       _sorting = sorting,
       _textDirection = textDirection;

  Animation<_SlotPose> _pose;
  bool _sorting;
  TextDirection _textDirection;
  double? _laidOutWidthProgress;
  final _trailingLayer = LayerHandle<TransformLayer>();
  final _handleLayer = LayerHandle<TransformLayer>();
  final _handleClip = LayerHandle<ClipRectLayer>();

  set pose(Animation<_SlotPose> value) {
    if (identical(value, _pose)) {
      return;
    }
    if (attached) {
      _pose.removeListener(_handleTick);
      value.addListener(_handleTick);
    }
    _pose = value;
    markNeedsLayout();
  }

  set sorting(bool value) {
    if (value == _sorting) {
      return;
    }
    _sorting = value;
    markNeedsLayout();
  }

  set textDirection(TextDirection value) {
    if (value == _textDirection) {
      return;
    }
    _textDirection = value;
    markNeedsLayout();
  }

  RenderBox get _trailing => firstChild!;

  RenderBox? get _handle => childAfter(firstChild!);

  /// To the card's edge, past the row's padding or the window's safe area.
  double get _edgeGap {
    var card = parent;
    while (card != null && card is! RenderCardSurface) {
      card = card.parent;
    }
    if (card is! RenderCardSurface) {
      return 0;
    }
    final left = localToGlobal(Offset.zero, ancestor: card).dx;
    return _textDirection == TextDirection.rtl
        ? left
        : card.size.width - left - size.width;
  }

  void _handleTick() {
    final resizing =
        _laidOutWidthProgress != null &&
        _laidOutWidthProgress != _pose.value.width;
    if (resizing) {
      markNeedsLayout();
    } else {
      markNeedsPaint();
    }
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SlotParentData) {
      child.parentData = _SlotParentData();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _pose.addListener(_handleTick);
  }

  @override
  void detach() {
    _pose.removeListener(_handleTick);
    super.detach();
  }

  @override
  void dispose() {
    _trailingLayer.layer = null;
    _handleLayer.layer = null;
    _handleClip.layer = null;
    super.dispose();
  }

  double _lerpWidth(double trailing, double? handle) => handle == null
      ? trailing
      : lerpDouble(trailing, handle, _pose.value.width)!;

  @override
  double computeMinIntrinsicWidth(double height) => _lerpWidth(
    _trailing.getMinIntrinsicWidth(height),
    _handle?.getMinIntrinsicWidth(height),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => _lerpWidth(
    _trailing.getMaxIntrinsicWidth(height),
    _handle?.getMaxIntrinsicWidth(height),
  );

  @override
  double computeMinIntrinsicHeight(double width) => math.max(
    _trailing.getMinIntrinsicHeight(width),
    _handle?.getMinIntrinsicHeight(width) ?? 0,
  );

  @override
  double computeMaxIntrinsicHeight(double width) => math.max(
    _trailing.getMaxIntrinsicHeight(width),
    _handle?.getMaxIntrinsicHeight(width) ?? 0,
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final loose = constraints.loosen();
    final trailing = _trailing.getDryLayout(loose);
    final handle = _handle?.getDryLayout(loose);
    return constraints.constrain(
      Size(
        _lerpWidth(trailing.width, handle?.width),
        math.max(trailing.height, handle?.height ?? 0),
      ),
    );
  }

  @override
  void performLayout() {
    final loose = constraints.loosen();
    final trailing = _trailing..layout(loose, parentUsesSize: true);
    final handle = _handle?..layout(loose, parentUsesSize: true);
    final resizes = handle != null && handle.size.width != trailing.size.width;
    _laidOutWidthProgress = resizes ? _pose.value.width : null;
    size = constraints.constrain(
      Size(
        _lerpWidth(trailing.size.width, handle?.size.width),
        math.max(trailing.size.height, handle?.size.height ?? 0),
      ),
    );
    for (final child in [trailing, ?handle]) {
      (child.parentData! as _SlotParentData).offset = Offset(
        _textDirection == TextDirection.rtl ? 0 : size.width - child.size.width,
        (size.height - child.size.height) / 2,
      );
    }
  }

  Matrix4 _transformOf(RenderBox child) {
    final offset = (child.parentData! as _SlotParentData).offset;
    if (child != _trailing) {
      final hidden = 1 - _pose.value.handle;
      final shift = hidden == 0 ? 0 : hidden * (child.size.width + _edgeGap);
      return Matrix4.translationValues(
        offset.dx + (_textDirection == TextDirection.rtl ? -shift : shift),
        offset.dy,
        0,
      );
    }
    final scale = _pose.value.trailing;
    return Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(
      offset.dx + child.size.width / 2 * (1 - scale),
      offset.dy + child.size.height / 2 * (1 - scale),
      0,
    );
  }

  TransformLayer? _paintChild(
    PaintingContext context,
    Offset offset,
    RenderBox child,
    TransformLayer? oldLayer,
  ) => context.pushTransform(
    needsCompositing,
    offset,
    _transformOf(child),
    (context, offset) => context.paintChild(child, offset),
    oldLayer: oldLayer,
  );

  void _paintHandle(PaintingContext context, Offset offset, RenderBox handle) {
    final hidden = 1 - _pose.value.handle;
    final gap = hidden > 0 ? _edgeGap : 0.0;
    void paint(PaintingContext context, Offset offset) {
      _handleLayer.layer = _paintChild(
        context,
        offset,
        handle,
        _handleLayer.layer,
      );
    }

    if (hidden * (handle.size.width + gap) <= gap) {
      _handleClip.layer = null;
      paint(context, offset);
      return;
    }
    final place = (handle.parentData! as _SlotParentData).offset & handle.size;
    _handleClip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      EdgeInsetsDirectional.only(
        end: gap,
      ).resolve(_textDirection).inflateRect(place),
      paint,
      oldLayer: _handleClip.layer,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final (width: _, handle: shown, :trailing) = _pose.value;
    _trailingLayer.layer = trailing <= 0
        ? null
        : _paintChild(context, offset, _trailing, _trailingLayer.layer);
    final handle = _handle;
    if (handle == null || shown <= 0) {
      _handleLayer.layer = null;
      _handleClip.layer = null;
      return;
    }
    _paintHandle(context, offset, handle);
  }

  bool _hitTestChild(
    BoxHitTestResult result,
    Offset position,
    RenderBox child,
  ) => result.addWithPaintTransform(
    transform: _transformOf(child),
    position: position,
    hitTest: (result, position) => child.hitTest(result, position: position),
  );

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final handle = _handle;
    if (handle != null && _hitTestChild(result, position, handle)) {
      return true;
    }
    return !_sorting &&
        _pose.value.trailing > 0 &&
        _hitTestChild(result, position, _trailing);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transformOf(child));
  }
}
