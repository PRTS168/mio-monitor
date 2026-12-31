part of 'list.dart';

/// Grouped runs as Material 3 Expressive's segmented lists, or divided by lines.
class SegmentedListScope extends InheritedWidget {
  const SegmentedListScope({
    super.key,
    required this.segmented,
    required super.child,
  });

  final bool segmented;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<SegmentedListScope>()
          ?.segmented ??
      false;

  @override
  bool updateShouldNotify(SegmentedListScope oldWidget) =>
      segmented != oldWidget.segmented;
}

const _listSegmentGap = 2.0;

double listSegmentGapOf(BuildContext context) =>
    SegmentedListScope.of(context) ? _listSegmentGap : 0;

// Material rounds a run's ends at 16, the corners between its rows at 4 and a
// hovered row at 12, and a held or focused row at 16 all round.
const _segmentCorner = AppCorner.listGroup * 4 / 16;
const _hoveredSegmentCorner = AppCorner.listGroup * 12 / 16;
const _draggedSegmentLayer = 0.16;

StateShapes _segmentStateShapes() {
  final full = AppShape.all(AppCorner.listGroup);
  return (
    pressed: full,
    focused: full,
    hovered: AppShape.all(_hoveredSegmentCorner),
  );
}

// Stays round a row in either style, so switching keeps the row's focus. The last
// row of a list of fixed extent keeps the gap, to stand as tall.
class _SegmentGap extends SingleChildRenderObjectWidget {
  const _SegmentGap({
    required this.gap,
    required this.last,
    required super.child,
  });

  final double gap;
  final bool last;

  @override
  _RenderSegmentGap createRenderObject(BuildContext context) =>
      _RenderSegmentGap(gap, last);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSegmentGap renderObject,
  ) {
    renderObject
      ..gap = gap
      ..last = last;
  }
}

class _RenderSegmentGap extends RenderShiftedBox {
  _RenderSegmentGap(this._gap, this._last) : super(null);

  double _gap;

  set gap(double value) {
    if (_gap == value) {
      return;
    }
    _gap = value;
    markNeedsLayout();
  }

  bool _last;

  set last(bool value) {
    if (_last == value) {
      return;
    }
    _last = value;
    markNeedsLayout();
  }

  double get _intrinsicGap => _last ? 0 : _gap;

  double _gapOf(BoxConstraints constraints) =>
      _last && !constraints.hasTightHeight ? 0 : _gap;

  Size _sizeOf(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) layoutChild,
  ) {
    final gap = _gapOf(constraints);
    final size = layoutChild(
      child!,
      constraints.deflate(EdgeInsets.only(bottom: gap)),
    );
    return constraints.constrain(Size(size.width, size.height + gap));
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(width) + _intrinsicGap;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(width) + _intrinsicGap;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _sizeOf(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) => child!.getDryBaseline(
    constraints.deflate(EdgeInsets.only(bottom: _gapOf(constraints))),
    baseline,
  );

  @override
  void performLayout() {
    size = _sizeOf(constraints, ChildLayoutHelper.layoutChild);
  }
}
