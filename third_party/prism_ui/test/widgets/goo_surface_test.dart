import 'dart:math' as math;

import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void _noop() {}

void main() {
  const field = Rect.fromLTWH(0, 0, 300, 44);
  const cancel = Rect.fromLTWH(312, 0, 44, 44);
  final swollen = field.inflate(8);

  test('neighbors at rest keep apart, and a press flows them together', () {
    expect(
      gooOutline([field, cancel], [8]).contains(const Offset(306, 22)),
      isFalse,
    );

    const gap = Offset(310, 22);
    expect(gooOutline([swollen, cancel], [16]).contains(gap), isTrue);
    expect(gooOutline([swollen, cancel], [0]).contains(gap), isFalse);
  });

  test('a neck stays narrower than the pills it joins', () {
    final outline = gooOutline([swollen, cancel], [16]);

    expect(outline.contains(const Offset(310, 2)), isFalse);
    expect(outline.contains(const Offset(310, 42)), isFalse);
  });

  test('a long pill flows into a rectangle without a break', () {
    const blend = 14.0;
    const rect = Rect.fromLTWH(-39.8, -8.7, 53.2, 38);
    const radius = 19.0;
    final pill = Rect.fromCenter(center: Offset.zero, width: 114, height: 38);

    double distance(Rect box, double corner, Offset point) {
      final from = point - box.center;
      final x = from.dx.abs() - box.width / 2 + corner;
      final y = from.dy.abs() - box.height / 2 + corner;
      return Offset(math.max(x, 0), math.max(y, 0)).distance +
          math.min(math.max(x, y), 0) -
          corner;
    }

    final outline = gooPairOutline(rect, radius, pill, blend);
    final bounds = rect.expandToInclude(pill).inflate(blend);
    for (var x = bounds.left; x < bounds.right; x++) {
      for (var y = bounds.top; y < bounds.bottom; y++) {
        final point = Offset(x, y);
        final a = distance(rect, radius, point);
        final b = distance(pill, pill.height / 2, point);
        final share = (0.5 + 0.5 * (b - a) / blend).clamp(0.0, 1.0);
        final depth = b + (a - b) * share - blend * share * (1 - share);
        if (depth.abs() > 1.2) {
          expect(outline.contains(point), depth < 0, reason: '$point');
        }
      }
    }
  });

  testWidgets('buttons under a goo surface stand on its panes', (tester) async {
    await tester.pumpWidget(
      const TestApp(
        child: Center(
          child: GooSurface(
            color: Colors.white,
            child: TonalButtonTheme(
              glass: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElasticPress(
                    child: IconButton(
                      onPressed: _noop,
                      icon: GlyphIcon(Glyphs.close),
                    ),
                  ),
                  TonalButtonGroup(
                    children: [
                      IconButton(
                        onPressed: _noop,
                        icon: GlyphIcon(Glyphs.caretDown),
                      ),
                      IconButton(
                        onPressed: _noop,
                        icon: GlyphIcon(Glyphs.chevronDown),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(GooPane), findsNWidgets(2));
    expect(find.byType(LiquidGlass), findsNothing);
  });

  testWidgets('a press behind a repaint boundary still reshapes its pane', (
    tester,
  ) async {
    await tester.pumpWidget(
      const TestApp(
        child: Center(
          child: GooSurface(
            color: Colors.white,
            child: Opacity(
              opacity: 1,
              child: ElasticPress(
                child: GooPane(
                  child: ColoredBox(
                    color: Color(0xFF2196F3),
                    child: SizedBox.square(dimension: 44),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final surface = tester.renderObject(find.byType(GooSurface));
    var paints = 0;
    debugProfilePaintsEnabled = true;
    debugOnProfilePaint = (object) {
      if (identical(object, surface)) {
        paints++;
      }
    };
    try {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(GooPane)),
      );
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(paints, greaterThanOrEqualTo(4));
      await gesture.up();
    } finally {
      debugProfilePaintsEnabled = false;
      debugOnProfilePaint = null;
    }
    await tester.pumpAndSettle();
  });

  testWidgets('a pressed search field swells and follows the finger', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestApp(
        child: Surface(
          child: Center(
            child: SizedBox(
              width: 300,
              child: GooSurface(
                color: Colors.white,
                child: ElasticPress(
                  child: GooPane(child: SearchField(onChanged: (_) {})),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final pane = tester.renderObject<RenderBox>(find.byType(GooPane));
    final rest = Offset.zero & pane.size;
    expect(ElasticPress.paintBoundsOf(pane), rest);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SearchField)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final pressed = ElasticPress.paintBoundsOf(pane);
    expect(pressed.width, greaterThan(rest.width));
    expect(pressed.center, offsetMoreOrLessEquals(rest.center));

    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(ElasticPress.paintBoundsOf(pane).center.dy, greaterThan(22));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(ElasticPress.paintBoundsOf(pane), rest);
  });
}
