import 'package:flutter/widgets.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/theme_data.dart';

const _liftDistance = 16.0;

/// How far a header has lifted off what scrolled [distance] under it.
double pinnedHeaderLift(double distance) =>
    (distance / _liftDistance).clamp(0.0, 1.0);

List<BoxShadow> pinnedHeaderShadows(ColorScheme colorScheme, double lift) {
  final strength = shadowStrengthOf(colorScheme);
  return [
    BoxShadow(
      color: colorScheme.shadow.withValues(alpha: 0.08 * strength * lift),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: colorScheme.shadow.withValues(alpha: 0.04 * strength * lift),
      blurRadius: 3,
      offset: const Offset(0, 1),
    ),
  ];
}

/// Keeps scrolled rows from showing around the top corners of a pinned
/// header: the page's color from [above] the header to [depth] inside it, or
/// nothing at no [depth].
class PinnedHeaderCover extends StatelessWidget {
  const PinnedHeaderCover({
    super.key,
    required this.above,
    required this.depth,
    required this.child,
  });

  final double above;
  final double depth;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      if (depth > 0)
        Positioned(
          top: -above,
          left: 0,
          right: 0,
          height: above + depth,
          child: ColoredBox(
            color: context.surfaceLevel.colorOf(context.colorScheme),
          ),
        ),
      child,
    ],
  );
}
