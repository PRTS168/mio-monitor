part of 'list.dart';

/// Draws a row's bottom separator from where its title starts, and drops it
/// whenever this row or the one below is highlighted, as iOS grouped lists
/// do. The row below is found through the render tree, so a list only has to
/// stack its rows for them to see each other.
class _ListRowSeparator extends SingleChildRenderObjectWidget {
  final bool separated;
  final bool emphasized;
  final WidgetStatesController states;
  final double endIndent;
  final _Underlay underlay;

  const _ListRowSeparator({
    required this.separated,
    required this.emphasized,
    required this.states,
    required this.endIndent,
    required this.underlay,
    required super.child,
  });

  Color _color(BuildContext context) => Divider.colorOf(context);

  @override
  _RenderListRowSeparator createRenderObject(BuildContext context) =>
      _RenderListRowSeparator(
        separated: separated,
        emphasized: emphasized,
        states: states,
        remote: RemoteFocusAdapter.isEnabledOf(context),
        endIndent: endIndent,
        underlay: underlay,
        color: _color(context),
        textDirection: Directionality.of(context),
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderListRowSeparator renderObject,
  ) {
    renderObject
      ..separated = separated
      ..emphasized = emphasized
      ..states = states
      ..remote = RemoteFocusAdapter.isEnabledOf(context)
      ..endIndent = endIndent
      ..underlay = underlay
      ..color = _color(context)
      ..textDirection = Directionality.of(context)
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    // A reorder hands a row a new neighbour below without changing any of
    // its own properties.
    if (separated) {
      renderObject.markNeedsPaint();
    }
  }
}

typedef _Underlay = ({Color color, bool above, bool below});

class _ListRowSeparatorStart extends SingleChildRenderObjectWidget {
  const _ListRowSeparatorStart({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderListRowSeparatorStart();
}

class _RenderListRowSeparatorStart extends RenderProxyBox {
  _RenderListRowSeparator? _row;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    var node = parent;
    while (node != null && node is! _RenderListRowSeparator) {
      node = node.parent;
    }
    _row = node as _RenderListRowSeparator?;
    _row?._start = this;
  }

  @override
  void detach() {
    if (_row?._start == this) {
      _row!._start = null;
    }
    _row = null;
    super.detach();
  }
}

class _RenderListRowSeparator extends RenderProxyBox {
  _RenderListRowSeparator({
    required bool separated,
    required bool emphasized,
    required WidgetStatesController states,
    required bool remote,
    required double endIndent,
    required _Underlay underlay,
    required Color color,
    required TextDirection textDirection,
    required double devicePixelRatio,
  }) : _separated = separated,
       _emphasized = emphasized,
       _states = states,
       _remote = remote,
       _endIndent = endIndent,
       _underlay = underlay,
       _color = color,
       _textDirection = textDirection,
       _devicePixelRatio = devicePixelRatio {
    _highlighted = _resolveHighlighted();
  }

  static const _maxSearchDepth = 32;

  _RenderListRowSeparatorStart? _start;
  late bool _highlighted;
  double? _paintedOverhang;
  double? _settlingOverhang;
  bool _realignRequested = false;

  bool _separated;

  set separated(bool value) {
    if (_separated == value) {
      return;
    }
    _separated = value;
    markNeedsPaint();
  }

  bool _emphasized;

  set emphasized(bool value) {
    if (_emphasized == value) {
      return;
    }
    _emphasized = value;
    _updateHighlighted();
  }

  WidgetStatesController _states;

  set states(WidgetStatesController value) {
    if (_states == value) {
      return;
    }
    if (attached) {
      _states.removeListener(_updateHighlighted);
      value.addListener(_updateHighlighted);
    }
    _states = value;
    _updateHighlighted();
  }

  bool _remote;

  set remote(bool value) {
    if (_remote == value) {
      return;
    }
    _remote = value;
    _updateHighlighted();
  }

  double _endIndent;

  set endIndent(double value) {
    if (_endIndent == value) {
      return;
    }
    _endIndent = value;
    markNeedsPaint();
  }

  _Underlay _underlay;

  set underlay(_Underlay value) {
    if (_underlay == value) {
      return;
    }
    _underlay = value;
    markNeedsPaint();
  }

  Color _color;

  set color(Color value) {
    if (_color == value) {
      return;
    }
    _color = value;
    markNeedsPaint();
  }

  TextDirection _textDirection;

  set textDirection(TextDirection value) {
    if (_textDirection == value) {
      return;
    }
    _textDirection = value;
    markNeedsPaint();
  }

  double _devicePixelRatio;

  set devicePixelRatio(double value) {
    if (_devicePixelRatio == value) {
      return;
    }
    _devicePixelRatio = value;
    markNeedsPaint();
  }

  double get _thickness {
    final pixels = (_devicePixelRatio * 0.75).round();
    return (pixels < 1 ? 1 : pixels) / _devicePixelRatio;
  }

  bool _resolveHighlighted() {
    if (_emphasized) {
      return true;
    }
    final states = _states.value;
    return states.contains(WidgetState.pressed) ||
        (states.contains(WidgetState.focused) &&
            (_remote || FocusMovedByKey.instance.value));
  }

  void _updateHighlighted() {
    final highlighted = _resolveHighlighted();
    if (_highlighted == highlighted) {
      return;
    }
    _highlighted = highlighted;
    markNeedsPaint();
    _neighbour(below: false)?.markNeedsPaint();
  }

  static bool _stacksUpwards(RenderObject parent) => switch (parent) {
    RenderSliver(:final constraints) =>
      constraints.axisDirection == AxisDirection.up,
    RenderViewportBase(:final axisDirection) =>
      axisDirection == AxisDirection.up,
    _ => false,
  };

  /// Whether the lazy list holding [node] has a row past it, built or not.
  static bool _listGoesOn(RenderObject node, {required bool next}) {
    final data = node.parentData;
    if (data is! SliverMultiBoxAdaptorParentData || node is! RenderBox) {
      return false;
    }
    if (!next) {
      return data.index! > 0;
    }
    final end = (data.layoutOffset ?? 0) + node.size.height;
    final extent = (node.parent! as RenderSliver).geometry!.scrollExtent;
    return extent - end > 0.01;
  }

  _RenderListRowSeparator? _neighbour({required bool below}) {
    RenderObject node = this;
    RenderObject? candidate;
    var next = below;
    for (var depth = 0; candidate == null; depth++) {
      final parent = node.parent;
      if (parent == null || depth == _maxSearchDepth) {
        return null;
      }
      final data = node.parentData;
      if (data is ContainerParentDataMixin<RenderObject>) {
        next = below != _stacksUpwards(parent);
        candidate = next ? data.nextSibling : data.previousSibling;
        // The row above is looked up during layout too, before the list has an
        // extent to compare with.
        if (candidate == null &&
            (parent is! RenderSliver ||
                (below && _listGoesOn(node, next: next)))) {
          return null;
        }
      }
      node = parent;
    }
    for (var depth = 0; candidate != null; depth++) {
      if (candidate is _RenderListRowSeparator) {
        return candidate;
      }
      if (depth == _maxSearchDepth) {
        return null;
      }
      candidate = _nearestChild(candidate, first: next);
    }
    return null;
  }

  static RenderObject? _nearestChild(
    RenderObject parent, {
    required bool first,
  }) {
    if (parent
        case final ContainerRenderObjectMixin<
              RenderObject,
              ContainerParentDataMixin<RenderObject>
            >
            children when parent is RenderSliver) {
      return first ? children.firstChild : children.lastChild;
    }
    RenderObject? onlyChild;
    var childCount = 0;
    parent.visitChildren((child) {
      onlyChild = child;
      childCount++;
    });
    return childCount == 1 ? onlyChild : null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _states.addListener(_updateHighlighted);
    FocusMovedByKey.instance.addListener(_updateHighlighted);
    _highlighted = _resolveHighlighted();
    _PixelRealignment.watch(this);
  }

  @override
  void detach() {
    _PixelRealignment.unwatch(this);
    _states.removeListener(_updateHighlighted);
    FocusMovedByKey.instance.removeListener(_updateHighlighted);
    super.detach();
  }

  /// Null while an ancestor has stopped painting the row, such as a sliver
  /// that moved it into its keep-alive bucket: its paint transform is then
  /// all zeros, which [localToGlobal] turns into NaN.
  double? _pixelOverhang() {
    final deviceBottom =
        localToGlobal(Offset(0, size.height)).dy * _devicePixelRatio;
    if (!deviceBottom.isFinite) {
      return null;
    }
    return deviceBottom - (deviceBottom + 1e-3).floorToDouble();
  }

  /// Returns whether the row needs another frame, either to see it stop
  /// moving or to repaint: this runs after the frame has painted, when a
  /// [markNeedsPaint] no longer schedules one.
  bool _realign() {
    final painted = _paintedOverhang;
    if (painted == null) {
      return false;
    }
    final overhang = _pixelOverhang();
    if (overhang == null) {
      return false;
    }
    bool same(double? other) =>
        other != null && (overhang - other).abs() < 0.01;
    if (same(painted)) {
      _settlingOverhang = null;
      return false;
    }
    if (!same(_settlingOverhang)) {
      _settlingOverhang = overhang;
      return true;
    }
    if (_realignRequested) {
      return false;
    }
    _realignRequested = true;
    markNeedsPaint();
    return true;
  }

  @override
  void performLayout() {
    super.performLayout();
    // A lazily built row arrives below a row that has already painted.
    if (_highlighted) {
      _neighbour(below: false)?.markNeedsPaint();
    }
  }

  bool _paintsUnder({required bool below}) {
    RenderObject node = this;
    for (var parent = node.parent; parent != null; parent = node.parent) {
      final data = node.parentData;
      final next = below != _stacksUpwards(parent);
      if (data is SliverMultiBoxAdaptorParentData) {
        if (_listGoesOn(node, next: next)) {
          return next;
        }
      } else if (data is ContainerParentDataMixin<RenderObject> &&
          (parent is RenderSliver || parent is RenderFlex) &&
          (next ? data.nextSibling : data.previousSibling) != null) {
        // A main axis sliver group paints its first sliver last.
        return next == (parent is RenderFlex);
      }
      node = parent;
    }
    return false;
  }

  /// Two antialiased edges that meet inside a device pixel leave it partly
  /// bare, so the row that paints first runs a pixel under the other.
  void _paintUnderlay(Canvas canvas, Offset offset) {
    final (:color, :above, :below) = _underlay;
    final pixel = 1 / _devicePixelRatio;
    final paint = Paint()..color = color;
    void paintAt(double edge) => canvas.drawRect(
      Rect.fromLTWH(0, edge - pixel, size.width, pixel * 2).shift(offset),
      paint,
    );
    if (above && _paintsUnder(below: false)) {
      paintAt(0);
    }
    if (below && _paintsUnder(below: true)) {
      paintAt(size.height);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _paintUnderlay(context.canvas, offset);
    super.paint(context, offset);
    _paintedOverhang = null;
    _realignRequested = false;
    if (!_separated || _highlighted) {
      return;
    }
    if (_neighbour(below: true)?._highlighted ?? false) {
      return;
    }
    final start = _start;
    final title = start != null && start.hasSize
        ? MatrixUtils.transformRect(
            start.getTransformTo(this),
            Offset.zero & start.size,
          )
        : null;
    final (left, right) = switch (_textDirection) {
      TextDirection.ltr => (title?.left ?? 0.0, size.width - _endIndent),
      TextDirection.rtl => (_endIndent, title?.right ?? size.width),
    };
    // Layout is not snapped to device pixels, and a line straddling pixel rows
    // renders with faint, blurred edges.
    final overhang = _pixelOverhang() ?? 0;
    _paintedOverhang = overhang;
    final bottom = size.height - overhang / _devicePixelRatio;
    context.canvas.drawRect(
      Rect.fromLTRB(left, bottom - _thickness, right, bottom).shift(offset),
      Paint()..color = _color,
    );
  }
}

/// Scrolling, sheets and transitions move a painted row without repainting
/// it, which can leave its line between device pixels. Once nothing is moving
/// any more, a row whose line drifted off the pixel grid paints again.
abstract final class _PixelRealignment {
  static final _rows = <_RenderListRowSeparator>{};
  static var _listening = false;

  static void watch(_RenderListRowSeparator row) {
    _rows.add(row);
    if (!_listening) {
      _listening = true;
      SchedulerBinding.instance.addPersistentFrameCallback(_check);
    }
  }

  static void unwatch(_RenderListRowSeparator row) => _rows.remove(row);

  static void _check(Duration _) {
    if (_rows.isEmpty || SchedulerBinding.instance.hasScheduledFrame) {
      return;
    }
    var needsFrame = false;
    for (final row in _rows) {
      needsFrame = row._realign() || needsFrame;
    }
    if (needsFrame) {
      SchedulerBinding.instance.scheduleFrame();
    }
  }
}
