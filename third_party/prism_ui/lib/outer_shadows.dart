import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Casts [shadows] only outside [outline], which [bounds] holds, each drawn
/// by [draw].
void paintOuterShadows(
  Canvas canvas,
  Path outline,
  Rect bounds,
  List<BoxShadow> shadows,
  void Function(BoxShadow shadow) draw,
) {
  var reach = 0.0;
  for (final shadow in shadows) {
    reach = math.max(
      reach,
      shadow.offset.distance + shadow.spreadRadius + shadow.blurRadius * 2,
    );
  }
  canvas
    ..save()
    ..clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(bounds.inflate(reach))
        ..addPath(outline, Offset.zero),
    );
  shadows.forEach(draw);
  canvas.restore();
}
