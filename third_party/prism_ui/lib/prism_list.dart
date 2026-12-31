import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/list.dart';
import 'package:prism_ui/sliver_list/super_sliver_list.dart';

export 'package:prism_ui/sliver_list/super_sliver_list.dart'
    show ListController;

/// The app's lazily built list. A far jump, such as dragging the scrollbar,
/// places rows it has not laid out yet at [estimatedItemExtent] instead of
/// laying out every row it passes, as [SliverList] does.
class SliverPrismList extends StatelessWidget {
  static const defaultEstimatedItemExtent = 64.0;

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double gap;

  /// For a table alone. Rows of a list stand by their content.
  final double? itemExtent;

  /// A real row every other one stands as tall as, laid out once to measure,
  /// for a long list whose rows differ too much for [estimatedItemExtent].
  final Widget? prototypeItem;
  final double estimatedItemExtent;
  final ChildIndexGetter? findChildIndexCallback;
  final ListController? listController;
  final bool addRepaintBoundaries;

  /// Off where nothing in a row asks to be kept alive, which spares each row
  /// the elements that would listen for it.
  final bool addAutomaticKeepAlives;

  /// Off where a row holds several items that each carry their own index.
  final bool addSemanticIndexes;
  final bool anchorAtEnd;

  const SliverPrismList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.gap = 0,
    this.itemExtent,
    this.prototypeItem,
    this.estimatedItemExtent = SliverPrismList.defaultEstimatedItemExtent,
    this.findChildIndexCallback,
    this.listController,
    this.addRepaintBoundaries = true,
    this.addAutomaticKeepAlives = true,
    this.addSemanticIndexes = true,
    this.anchorAtEnd = false,
  }) : assert(listController == null || (gap == 0 && itemExtent == null)),
       assert(
         prototypeItem == null ||
             (gap == 0 && itemExtent == null && listController == null),
       );

  // SuperSliverList takes a nonzero estimate for no index as every row's.
  double _estimate(int? index, double crossAxisExtent) {
    final extent = itemExtent ?? estimatedItemExtent;
    if (gap == 0) {
      return extent;
    }
    return switch (index) {
      null => 0,
      _ when index.isEven => extent,
      _ => gap,
    };
  }

  SliverChildBuilderDelegate _delegate() {
    if (gap == 0) {
      return SliverChildBuilderDelegate(
        itemBuilder,
        childCount: itemCount,
        findChildIndexCallback: findChildIndexCallback,
        addRepaintBoundaries: addRepaintBoundaries,
        addAutomaticKeepAlives: addAutomaticKeepAlives,
        addSemanticIndexes: addSemanticIndexes,
      );
    }
    final findChildIndex = findChildIndexCallback;
    return SliverChildBuilderDelegate(
      (context, index) => index.isEven
          ? itemBuilder(context, index ~/ 2)
          : SizedBox.square(dimension: gap),
      childCount: math.max(0, itemCount * 2 - 1),
      findChildIndexCallback: findChildIndex == null
          ? null
          : (key) => switch (findChildIndex(key)) {
              final index? => index * 2,
              null => null,
            },
      addRepaintBoundaries: addRepaintBoundaries,
      addAutomaticKeepAlives: addAutomaticKeepAlives,
      addSemanticIndexes: addSemanticIndexes,
      semanticIndexCallback: (_, index) => index.isEven ? index ~/ 2 : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final itemExtent = this.itemExtent;
    if (itemExtent != null && gap == 0) {
      return SliverFixedExtentList(
        itemExtent: itemExtent,
        delegate: _delegate(),
      );
    }
    if (prototypeItem case final prototypeItem?) {
      return SliverPrototypeExtentList(
        prototypeItem: prototypeItem,
        delegate: _delegate(),
      );
    }
    return SuperSliverList(
      delegate: _delegate(),
      listController: listController,
      extentEstimation: _estimate,
      anchorAtEnd: anchorAtEnd,
    );
  }
}

class PrismListView extends BoxScrollView {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double gap;

  /// For a table alone; see [SliverPrismList.itemExtent].
  final double? itemExtent;
  final Widget? prototypeItem;
  final double estimatedItemExtent;
  final ChildIndexGetter? findChildIndexCallback;
  final ListController? listController;
  final bool addRepaintBoundaries;
  final bool anchorAtEnd;

  const PrismListView({
    super.key,
    super.scrollDirection,
    super.reverse,
    super.controller,
    super.primary,
    super.physics,
    super.shrinkWrap,
    super.padding,
    super.scrollCacheExtent,
    super.clipBehavior,
    required this.itemCount,
    required this.itemBuilder,
    this.gap = 0,
    this.itemExtent,
    this.prototypeItem,
    this.estimatedItemExtent = SliverPrismList.defaultEstimatedItemExtent,
    this.findChildIndexCallback,
    this.listController,
    this.addRepaintBoundaries = true,
    this.anchorAtEnd = false,
  }) : super(semanticChildCount: itemCount);

  @override
  Widget buildChildLayout(BuildContext context) {
    return SliverPrismList(
      itemCount: itemCount,
      itemBuilder: itemBuilder,
      gap: gap,
      itemExtent: itemExtent,
      prototypeItem: prototypeItem,
      estimatedItemExtent: estimatedItemExtent,
      findChildIndexCallback: findChildIndexCallback,
      listController: listController,
      addRepaintBoundaries: addRepaintBoundaries,
      anchorAtEnd: anchorAtEnd,
    );
  }
}

/// A [SliverReorderableList] that jumps as [SliverPrismList] does.
class SliverPrismReorderableList extends SliverReorderableList {
  final double estimatedItemExtent;

  const SliverPrismReorderableList({
    super.key,
    required super.itemBuilder,
    required super.itemCount,
    required super.onReorderItem,
    super.proxyDecorator,
    super.prototypeItem,
    this.estimatedItemExtent = SliverPrismList.defaultEstimatedItemExtent,
  });

  @override
  SliverReorderableListState createState() =>
      _SliverPrismReorderableListState();
}

class _SliverPrismReorderableListState extends SliverReorderableListState {
  @override
  Widget build(BuildContext context) {
    final sliver = super.build(context);
    if (sliver is! SliverList) {
      return sliver;
    }
    final estimate = (widget as SliverPrismReorderableList).estimatedItemExtent;
    return SuperSliverList(
      delegate: sliver.delegate,
      extentEstimation: (_, _) => estimate,
    );
  }
}

/// Rows start their drag from their own [ReorderDragStartListener].
class PrismReorderableListView extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final ReorderCallback onReorderItem;
  final ReorderItemProxyDecorator proxyDecorator;
  final Widget? header;

  /// Ends the list, under the rows.
  final String? footer;
  final Widget? prototypeItem;
  final double estimatedItemExtent;
  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;
  final ScrollCacheExtent? scrollCacheExtent;

  const PrismReorderableListView({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.onReorderItem,
    required this.proxyDecorator,
    this.header,
    this.footer,
    this.prototypeItem,
    this.estimatedItemExtent = SliverPrismList.defaultEstimatedItemExtent,
    this.controller,
    this.padding,
    this.scrollCacheExtent,
  });

  @override
  Widget build(BuildContext context) {
    final header = this.header;
    final footer = this.footer;
    return CustomScrollView(
      controller: controller,
      scrollCacheExtent: scrollCacheExtent,
      slivers: [
        SliverPadding(
          padding: padding ?? EdgeInsets.zero,
          sliver: SliverMainAxisGroup(
            slivers: [
              if (header != null) SliverToBoxAdapter(child: header),
              SliverPrismReorderableList(
                itemCount: itemCount,
                itemBuilder: itemBuilder,
                onReorderItem: onReorderItem,
                proxyDecorator: proxyDecorator,
                prototypeItem: prototypeItem,
                estimatedItemExtent: estimatedItemExtent,
              ),
              if (footer != null)
                SliverToBoxAdapter(child: ListFooter(text: footer, last: true)),
            ],
          ),
        ),
      ],
    );
  }
}
