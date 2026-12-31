import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/scroll.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/view_scope.dart';

// A Flutter port may add a platform this SDK has no name for, so this package's
// platform switches take Android's branch with a wildcard.
bool isTouchPlatform(TargetPlatform platform) => switch (platform) {
  TargetPlatform.linux ||
  TargetPlatform.macOS ||
  TargetPlatform.windows => false,
  _ => true,
};

class BaseScrollBehavior extends ScrollBehavior {
  const BaseScrollBehavior({this.scrollbarPadding = EdgeInsets.zero});

  final EdgeInsets scrollbarPadding;

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.mouse,
    PointerDeviceKind.unknown,
  };

  bool showScrollbar(BuildContext context) =>
      !isTouchPlatform(getPlatform(context));

  /// Whether [context], a [Scrollable]'s own, bounces as on an iPhone: in the
  /// mobile view, whatever the system, all that scroll vertically do but those
  /// that ask to stop at their ends, as menus and the code editor.
  bool _bounces(BuildContext context) {
    final widget = context.widget;
    return widget is Scrollable &&
        widget.axis == Axis.vertical &&
        widget.physics is! ClampingScrollPhysics &&
        widget.physics is! NeverScrollableScrollPhysics &&
        (ViewScope.maybeIsMobileOf(context) ?? false);
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      _bounces(context) || getPlatform(context) == TargetPlatform.iOS
      ? const PromptScrollPhysics(
          parent: BouncingScrollPhysics(
            parent: RangeMaintainingScrollPhysics(),
          ),
        )
      : super.getScrollPhysics(context);

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (axisDirectionToAxis(details.direction) == Axis.horizontal ||
        !showScrollbar(context)) {
      return child;
    }
    return Scrollbar.ambient(
      controller: details.controller,
      padding: scrollbarPadding,
      child: child,
    );
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (_bounces(context)) {
      return child;
    }
    return switch (getPlatform(context)) {
      TargetPlatform.fuchsia => GlowingOverscrollIndicator(
        axisDirection: details.direction,
        color: Theme.of(context).colorScheme.secondary,
        child: child,
      ),
      TargetPlatform.iOS ||
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => child,
      _ => StretchingOverscrollIndicator(
        axisDirection: details.direction,
        clipBehavior: details.decorationClipBehavior ?? Clip.hardEdge,
        child: child,
      ),
    };
  }

  @override
  bool shouldNotify(covariant BaseScrollBehavior oldDelegate) {
    return oldDelegate.scrollbarPadding != scrollbarPadding;
  }
}

class HiddenBarScrollBehavior extends BaseScrollBehavior {
  const HiddenBarScrollBehavior();

  @override
  bool showScrollbar(BuildContext context) => false;
}

class ShowBarScrollBehavior extends BaseScrollBehavior {
  const ShowBarScrollBehavior({super.scrollbarPadding});

  @override
  bool showScrollbar(BuildContext context) => true;
}

/// Flutter's bounce holds back the first 3.5 dp of a drag, and again after a
/// pause in it. A UIScrollView does neither.
class PromptScrollPhysics extends ScrollPhysics {
  const PromptScrollPhysics({super.parent});

  @override
  PromptScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return PromptScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  double? get dragStartDistanceMotionThreshold => null;
}

class NextClampingScrollPhysics extends ClampingScrollPhysics {
  const NextClampingScrollPhysics({super.parent});

  @override
  NextClampingScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return NextClampingScrollPhysics(parent: buildParent(ancestor));
  }

  // iOS momentum is sized for its friction fling; a clamping one multiplies it.
  @override
  double carriedMomentum(double existingVelocity) => 0;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final Tolerance tolerance = toleranceFor(position);
    if (position.outOfRange) {
      double? end;
      if (position.pixels > position.maxScrollExtent) {
        end = position.maxScrollExtent;
      }
      if (position.pixels < position.minScrollExtent) {
        end = position.minScrollExtent;
      }
      assert(end != null);
      return ScrollSpringSimulation(
        spring,
        end!,
        end,
        min(0.0, velocity),
        tolerance: tolerance,
      );
    }
    if (velocity.abs() < tolerance.velocity) {
      return null;
    }
    if (velocity > 0.0 && position.pixels >= position.maxScrollExtent) {
      return null;
    }
    if (velocity < 0.0 && position.pixels <= position.minScrollExtent) {
      return null;
    }
    return ClampingScrollSimulation(
      position: position.pixels,
      velocity: velocity,
      tolerance: tolerance,
    );
  }
}

class FollowEndScrollPhysics extends ScrollPhysics {
  const FollowEndScrollPhysics({required this.isFollowing, super.parent});

  /// Bounces in the mobile view and stops at the ends in the desktop one, on
  /// every system.
  FollowEndScrollPhysics.of(BuildContext context, {required this.isFollowing})
    : super(
        parent: ViewScope.isMobileOf(context)
            ? null
            : const NextClampingScrollPhysics(),
      );

  final ValueGetter<bool> isFollowing;

  static bool isAtEnd(ScrollMetrics metrics) =>
      metrics.pixels >= metrics.maxScrollExtent - precisionErrorTolerance;

  @override
  FollowEndScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return FollowEndScrollPhysics(
      isFollowing: isFollowing,
      parent: buildParent(ancestor),
    );
  }

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (isFollowing() && isAtEnd(oldPosition)) {
      // Not newPosition: a burst takes two layouts, and the second is given the
      // offset the first one set.
      final pulledPast = oldPosition.pixels - oldPosition.maxScrollExtent;
      return newPosition.maxScrollExtent + max(0.0, pulledPast);
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

mixin ScrubbableScrollPosition on ScrollPosition {
  bool isScrubbing = false;
}

/// Where a page or sheet list opens: [initialScrollOffset] down from the top
/// the reader sees, which a reversed list reaches at its maximum offset. One
/// controller serves lists that read either way, as a feed and its grouped
/// form do, so only the list knows which offset is its top.
double initialPixelsFromTop(ScrollContext context, double initialScrollOffset) {
  if (context.axisDirection != AxisDirection.up) {
    return initialScrollOffset;
  }
  assert(initialScrollOffset == 0, 'A reversed list opens at its top.');
  return double.maxFinite;
}

/// Lays a list out in its first frame at an offset given past its end, as
/// one opening at its newest item asks with double.maxFinite. Flutter keeps
/// that offset through the first layout, which builds no item, and springs
/// back to the end a frame later, the first frame a pushed page moves in.
mixin InitialPixelsInRange on ScrollPosition {
  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (!hasContentDimensions && hasPixels) {
      final inRange = clampDouble(pixels, minScrollExtent, maxScrollExtent);
      if (inRange != pixels) {
        correctPixels(inRange);
        return false;
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}

/// Drags move the sheet until it opens fully, so a scrollbar hides till then.
mixin SheetScrollController on ScrollController {
  ValueListenable<bool> get sheetOpen;
}
