part of 'list.dart';

bool _isEnd(ItemPosition? position) =>
    position == ItemPosition.end || position == ItemPosition.startAndEnd;

BorderRadius listItemRadiusOf(
  ItemPosition? position, {
  bool segmented = false,
  ItemCornersProvider? corners,
}) {
  final isStart =
      position == ItemPosition.start || position == ItemPosition.startAndEnd;
  final between = segmented && position != null
      ? _segmentCorner
      : AppCorner.none;
  double cornerAt(double end) =>
      between + (AppCorner.listGroup - between) * end;
  return AppRadius.vertical(
    top: cornerAt(corners?.top ?? (isStart ? 1 : 0)),
    bottom: cornerAt(corners?.bottom ?? (_isEnd(position) ? 1 : 0)),
  );
}

/// What [trailing] keeps clear past what it draws, which a row takes off its
/// padding so that the drawing meets the margin.
double trailingInsetOf(Widget? trailing) => switch (trailing) {
  Switch() => Switch.edgeInset,
  Checkbox() => Checkbox.edgeInset,
  _ => 0,
};

class DecorationListItem extends StatefulWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final bool useItemIcon;
  final Widget? trailing;
  final bool? isSelected;
  final double? horizontalTitleGap;
  final EdgeInsetsGeometry? contentPadding;
  final VoidCallback? onPressed;
  final double? minVerticalPadding;
  final ListRowAlignment alignment;

  /// Never under the card's tap target, which would space the row apart from
  /// the rows it groups with.
  final bool invalid;

  /// Off for rows something else runs through, such as a rail, which a line
  /// under each row would cut.
  final bool separated;

  const DecorationListItem({
    super.key,
    this.contentPadding,
    required this.title,
    this.leading,
    this.useItemIcon = false,
    this.trailing,
    this.subtitle,
    this.isSelected,
    this.onPressed,
    this.horizontalTitleGap,
    this.minVerticalPadding,
    this.alignment = ListRowAlignment.center,
    this.invalid = false,
    this.separated = true,
  });

  @override
  State<DecorationListItem> createState() => _DecorationListItemState();
}

class _DecorationListItemState extends State<DecorationListItem> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final proxy = ProxyDecoratorProvider.of(context);
    final proxyDecorator = proxy?.isProxyDecorator ?? false;
    final sortable = SortableItem.maybeOf(context);
    final sorting = sortable?.sorting ?? false;
    final position = ItemPositionProvider.of(context)?.position;
    final isEnd = _isEnd(position);
    // A row outside a run has no neighbour to stand apart from.
    final segmented = position != null && SegmentedListScope.of(context);
    final dragged = segmented && proxyDecorator;
    final corners = ItemCornersProvider.of(context);
    var radius = listItemRadiusOf(
      position,
      segmented: segmented,
      corners: corners,
    );
    if (dragged) {
      // A held row is picked up full, so only the drop eases back to rest.
      final full = AppRadius.all(AppCorner.listGroup);
      radius = proxy!.dropping
          ? BorderRadius.lerp(radius, full, proxy.lift)!
          : full;
    }
    final insets = context.listInsets;
    final joins = position != null && !proxyDecorator;
    final row = _ListRowSeparator(
      separated: widget.separated && !segmented && !proxyDecorator && !isEnd,
      emphasized: widget.invalid,
      states: _states,
      endIndent: insets.leading,
      underlay: (
        color: context.raisedSurfaceLevel.colorOf(context.colorScheme),
        above: joins && radius.topLeft == Radius.zero,
        below: joins && radius.bottomLeft == Radius.zero,
      ),
      child: Card(
        shape: AppShape.of(radius),
        stateShapes: segmented && !dragged && !(corners?.partway ?? false)
            ? _segmentStateShapes()
            : null,
        fill: dragged
            ? Color.alphaBlend(
                context.colorScheme.onSurface.withValues(
                  alpha: _draggedSegmentLayer * proxy!.lift,
                ),
                context.raisedSurfaceLevel.colorOf(context.colorScheme),
              )
            : null,
        isError: widget.invalid,
        isSelected: widget.isSelected,
        padding: EdgeInsets.zero,
        statesController: _states,
        inert: sorting,
        onPressed: proxyDecorator ? null : widget.onPressed,
        child: _FillsBoundedHeight(
          child: ListRow(
            leading: widget.leading,
            useItemIcon: widget.useItemIcon,
            leadingIgnoresPointer: sorting,
            padding:
                widget.contentPadding ??
                EdgeInsetsDirectional.only(
                  start: insets.leading,
                  end: widget.trailing == null
                      ? insets.leading
                      : insets.trailing - trailingInsetOf(widget.trailing),
                ),
            title: _ListRowSeparatorStart(child: widget.title),
            subtitle: widget.subtitle,
            minVerticalPadding: widget.minVerticalPadding,
            alignment: widget.alignment,
            horizontalTitleGap: widget.horizontalTitleGap,
            trailing: sortable == null
                ? widget.trailing
                : SortableTrailing(item: sortable, child: widget.trailing),
          ),
        ),
      ),
    );
    // A change of the card's shape eases in over the button's own animation
    // duration, which would trail the lift; the clip follows it frame by frame.
    final lifted = !proxyDecorator
        ? row
        : ClipRSuperellipse(
            borderRadius: AppRadius.all(AppCorner.listGroup * proxy!.lift),
            child: row,
          );
    return position == null
        ? lifted
        : _SegmentGap(
            gap: segmented ? _listSegmentGap : 0,
            last: isEnd,
            child: lifted,
          );
  }
}

class _FillsBoundedHeight extends SingleChildRenderObjectWidget {
  const _FillsBoundedHeight({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFillsBoundedHeight();
}

class _RenderFillsBoundedHeight extends RenderProxyBox {
  BoxConstraints _childConstraints(BoxConstraints constraints) =>
      constraints.hasBoundedHeight
      ? constraints.tighten(height: constraints.maxHeight)
      : constraints;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      child?.getDryLayout(_childConstraints(constraints)) ??
      constraints.smallest;

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) => child?.getDryBaseline(_childConstraints(constraints), baseline);

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_childConstraints(constraints), parentUsesSize: true);
    size = child.size;
  }
}

class SelectedDecorationListItem extends StatelessWidget {
  final bool isSelected;
  final bool isEditing;
  final Widget title;
  final Widget? subtitle;
  final VoidCallback onSelected;
  final VoidCallback onPressed;
  final double? horizontalTitleGap;
  final bool invalid;
  final double? minVerticalPadding;

  const SelectedDecorationListItem({
    super.key,
    required this.isSelected,
    required this.onSelected,
    this.horizontalTitleGap,
    this.isEditing = false,
    this.invalid = false,
    required this.title,
    required this.onPressed,
    this.minVerticalPadding,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return DecorationListItem(
      title: title,
      minVerticalPadding: minVerticalPadding,
      isSelected: isSelected,
      invalid: invalid,
      horizontalTitleGap: horizontalTitleGap,
      onPressed: () {
        if (isEditing) {
          onSelected();
          return;
        }
        onPressed();
      },
      subtitle: subtitle,
      trailing: Checkbox(
        value: isSelected,
        isCircle: true,
        onChanged: (_) {
          onSelected();
        },
      ),
    );
  }
}
