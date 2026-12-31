import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

class LineChart extends StatefulWidget {
  const LineChart({
    super.key,
    required this.values,
    required this.revision,
    required this.capacity,
    required this.minScale,
    required this.color,
  }) : assert(capacity > 1),
       assert(minScale > 0);

  final List<double> values;

  /// Advances by one for each sample appended to [values]. Any other change,
  /// such as a clear, starts the chart over.
  final int revision;

  final int capacity;

  /// The least value the top stands for, so idle noise stays near the baseline.
  final double minScale;

  final Color color;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> {
  late _Series _series;

  @override
  void initState() {
    super.initState();
    _series = _Series.of(widget.values, widget.capacity);
  }

  @override
  void didUpdateWidget(LineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _series = _series.updated(
      widget.values,
      widget.capacity,
      widget.revision - oldWidget.revision,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _LineChartPainter(
          heights: _series.heights,
          capacity: widget.capacity,
          minScale: widget.minScale,
          color: widget.color,
        ),
      ),
    );
  }
}

@immutable
class _Series {
  _Series._(this.values) : heights = _blur(values);

  factory _Series.of(Iterable<double> window, int capacity) {
    final length = _length(capacity);
    final count = math.min(window.length, length);
    return _Series._(
      List.filled(length, 0.0)
        ..setAll(length - count, window.skip(window.length - count)),
    );
  }

  static int _length(int capacity) => capacity + radius + 1;

  static const _sigma = 1.5;
  static final radius = (_sigma * 2.5).ceil();
  static final _kernel = [
    for (var d = 0; d <= radius; d++) math.exp(-d * d / (2 * _sigma * _sigma)),
  ];

  final List<double> values;

  final List<double> heights;

  _Series updated(Iterable<double> window, int capacity, int appended) {
    if (_length(capacity) != values.length ||
        appended < 0 ||
        appended > window.length) {
      return _Series.of(window, capacity);
    }
    if (appended == 0) return this;
    final count = math.min(appended, values.length);
    return _Series._([
      ...values.skip(count),
      ...window.skip(window.length - count),
    ]);
  }

  static List<double> _blur(List<double> values) {
    return [for (var i = 0; i < values.length; i++) _blurAt(values, i)];
  }

  static double _blurAt(List<double> values, int i) {
    var sum = 0.0;
    var weight = 0.0;
    final from = math.max(i - radius, 0);
    final to = math.min(i + radius, values.length - 1);
    for (var j = from; j <= to; j++) {
      final w = _kernel[(j - i).abs()];
      sum += w * values[j];
      weight += w;
    }
    return sum / weight;
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required List<double> heights,
    required this.capacity,
    required double minScale,
    required this.color,
  }) : heights = _normalized(heights, minScale),
       _stroke = chartStroke(color, _strokeWidth),
       _fill = Paint()..color = color.withValues(alpha: color.a * 0.14);

  static const _strokeWidth = 2.0;

  /// As shares of the tallest.
  final List<double> heights;
  final int capacity;
  final Color color;
  final Paint _stroke;
  final Paint _fill;

  static List<double> _normalized(List<double> heights, double minScale) {
    final top = heights.fold(minScale, math.max);
    return [for (final height in heights) height / top];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= _strokeWidth) return;
    final step = size.width / (capacity - 1);
    final points = [
      for (final (i, height) in heights.indexed)
        Offset(
          size.width - (heights.length - 1 - i) * step,
          size.height - height * (size.height - _strokeWidth),
        ),
    ];
    final line = monotonePath(points);
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawPath(area, _fill)
      ..drawPath(line, _stroke)
      ..restore();
  }

  @override
  bool shouldRepaint(_LineChartPainter oldDelegate) =>
      oldDelegate.capacity != capacity ||
      oldDelegate.color != color ||
      !listEquals(oldDelegate.heights, heights);
}

Paint chartStroke(Color color, double width) => Paint()
  ..color = color
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..style = PaintingStyle.stroke;

Path monotonePath(List<Offset> points) {
  final path = Path();
  final m = points.length;
  if (m == 0) return path;
  path.moveTo(points.first.dx, points.first.dy);
  if (m == 1) return path;
  if (m == 2) {
    path.lineTo(points[1].dx, points[1].dy);
    return path;
  }

  final h = List<double>.filled(m - 1, 0);
  final d = List<double>.filled(m - 1, 0);
  for (var i = 0; i < m - 1; i++) {
    final dx = points[i + 1].dx - points[i].dx;
    h[i] = dx;
    d[i] = dx.abs() < 1e-6 ? 0 : (points[i + 1].dy - points[i].dy) / dx;
  }

  final t = List<double>.filled(m, 0);
  for (var i = 1; i < m - 1; i++) {
    if (d[i - 1] * d[i] <= 0) {
      t[i] = 0;
    } else {
      final w1 = 2 * h[i] + h[i - 1];
      final w2 = h[i] + 2 * h[i - 1];
      // Match the horizontal endpoint tangent as a neighbouring segment collapses.
      final weight = 2 * math.min(h[i - 1], h[i]) / (h[i - 1] + h[i]);
      t[i] = weight * (w1 + w2) / (w1 / d[i - 1] + w2 / d[i]);
    }
  }

  for (var i = 0; i < m - 1; i++) {
    if (d[i].abs() < 1e-9 || h[i] <= 1e-6) {
      t[i] = 0;
      t[i + 1] = 0;
    } else {
      final alpha = t[i] / d[i];
      final beta = t[i + 1] / d[i];
      final sumSq = alpha * alpha + beta * beta;
      if (sumSq > 9) {
        final tau = 3 / math.sqrt(sumSq);
        t[i] = tau * alpha * d[i];
        t[i + 1] = tau * beta * d[i];
      }
    }
  }

  for (var i = 0; i < m - 1; i++) {
    final dx = h[i];
    if (dx <= 1e-6) {
      path.lineTo(points[i + 1].dx, points[i + 1].dy);
      continue;
    }
    final minY = math.min(points[i].dy, points[i + 1].dy);
    final maxY = math.max(points[i].dy, points[i + 1].dy);
    final c1y = (points[i].dy + t[i] * dx / 3).clamp(minY, maxY);
    final c2y = (points[i + 1].dy - t[i + 1] * dx / 3).clamp(minY, maxY);
    final (from, to) = (points[i], points[i + 1]);
    path.cubicTo(from.dx + dx / 3, c1y, to.dx - dx / 3, c2y, to.dx, to.dy);
  }
  return path;
}
