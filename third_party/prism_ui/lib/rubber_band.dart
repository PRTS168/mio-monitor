/// UIKit's stiffness, read from iOS 27.
const rubberBandCoefficient = 0.55;

/// How far a drag [overshoot] past its limit moves what it pulls, which never
/// reaches [extent] either way.
double rubberBand(double overshoot, double extent) {
  if (overshoot == 0 || extent <= 0) {
    return 0;
  }
  final pull = 1 - 1 / (overshoot.abs() * rubberBandCoefficient / extent + 1);
  return pull * extent * overshoot.sign;
}
