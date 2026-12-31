import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

const _roboto = 'BoldTextRoboto';

/// With the black for its bold, which is hardly wider than the regular.
Future<void> _loadRoboto() {
  final fonts =
      '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts';
  final loader = FontLoader(_roboto);
  for (final weight in ['Regular', 'Black']) {
    final bytes = File('$fonts/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  return loader.load();
}

Widget _app({required bool bold, required Widget child}) => TestApp(
  theme: ThemeData(fontFamily: _roboto),
  child: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(boldText: bold),
      child: Builder(
        builder: (context) => MeasureScope(
          measure: Measure.of(context, 1),
          child: Center(child: child),
        ),
      ),
    ),
  ),
);

double _drawnWidth(WidgetTester tester, String text) => tester
    .renderObject<RenderParagraph>(find.text(text).first)
    .getMaxIntrinsicWidth(double.infinity);

void main() {
  setUpAll(_loadRoboto);

  testWidgets('a measured text is as wide as it is drawn', (tester) async {
    const text = Text(
      'Connections',
      style: TextStyle(inherit: false, fontFamily: _roboto, fontSize: 14),
    );
    final widths = <double>[];
    for (final bold in [false, true]) {
      late double measured;
      await tester.pumpWidget(
        _app(
          bold: bold,
          child: Builder(
            builder: (context) {
              measured = MeasureScope.of(context).computeTextSize(text).width;
              return text;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final drawn = _drawnWidth(tester, 'Connections');
      expect(measured, moreOrLessEquals(drawn, epsilon: 0.5), reason: '$bold');
      widths.add(measured);
    }
    expect(widths[1], greaterThan(widths[0] + 1));
  });

  testWidgets('a dock label cut off gets its tooltip, bold or not', (
    tester,
  ) async {
    const labels = ['Dashboard', 'Connections', 'Requests', 'Resources'];
    for (final (width, bold) in [
      for (var width = 200.0; width <= 300; width += 4)
        for (final bold in [false, true]) (width, bold),
    ]) {
      await tester.pumpWidget(
        _app(
          bold: bold,
          child: SizedBox(
            width: width,
            height: 62,
            child: FloatingNavigationBar(
              destinations: [
                for (final label in labels)
                  NavigationDestination(glyph: Glyphs.close, label: label),
              ],
              selectedIndex: 0,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in labels) {
        final line = tester.renderObject<RenderParagraph>(
          find.text(label).first,
        );
        final told = find.byWidgetPredicate(
          (widget) => widget is Tooltip && widget.message == label,
        );
        expect(
          line.didExceedMaxLines,
          told.evaluate().isNotEmpty,
          reason: '$label at $width, bold: $bold',
        );
      }
    }
  });

  testWidgets('a sidebar label that only bold cuts off gets its tooltip', (
    tester,
  ) async {
    Future<List<bool>> cutAndTold(String label, {required bool bold}) async {
      await tester.pumpWidget(
        _app(
          bold: bold,
          child: SizedBox(
            height: 400,
            child: NavigationSidebar(
              destinations: [
                NavigationDestination(glyph: Glyphs.pin, label: label),
              ],
              selectedIndex: 0,
              expanded: true,
              onSelected: (_) {},
              onToggle: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final line = tester.renderObject<RenderParagraph>(find.text(label));
      final tooltip = find.byWidgetPredicate(
        (widget) => widget is Tooltip && widget.message == label,
      );
      return [line.didExceedMaxLines, tooltip.evaluate().isNotEmpty];
    }

    var onlyBold = 0;
    for (var letters = 10; letters < 24; letters++) {
      for (final end in ['', 'l', 'll']) {
        final label = 'n' * letters + end;
        final regular = await cutAndTold(label, bold: false);
        final bold = await cutAndTold(label, bold: true);
        expect(regular.first, regular.last, reason: label);
        expect(bold.first, bold.last, reason: '$label, bold');
        onlyBold += bold.first && !regular.first ? 1 : 0;
      }
    }
    expect(onlyBold, greaterThan(0));
  });

  testWidgets('the segment labels under the lens are laid out bold too', (
    tester,
  ) async {
    Future<List<TextPainter>> labels({required bool bold}) async {
      await tester.pumpWidget(
        _app(
          bold: bold,
          child: SizedBox(
            width: 300,
            child: SegmentedControl<int>(
              segments: const [(0, 'Rule'), (1, 'Global')],
              value: 0,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final paint = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter.runtimeType.toString() == '_LensLabels',
        ),
      );
      return (paint.painter! as dynamic).labels as List<TextPainter>;
    }

    final regular = (await labels(bold: false)).last.width;
    final bold = (await labels(bold: true)).last.width;
    expect(bold, greaterThan(regular));
    expect(bold, moreOrLessEquals(_drawnWidth(tester, 'Global'), epsilon: 0.5));
  });

  testWidgets('an edit menu leaves a bold label the room a regular one has', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final controller = TextEditingController(text: 'alpha beta');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      TestApp(
        theme: ThemeData(fontFamily: _roboto),
        child: HostScaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: TextField(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final word =
        tester.getTopLeft(find.byType(EditableText)) + const Offset(10, 8);
    await tester.tapAt(word);
    await tester.pump(kDoubleTapMinTime);
    await tester.tapAt(word);
    await tester.pumpAndSettle();
    final menu = find
        .ancestor(of: find.text('Copy'), matching: find.byType(Surface))
        .first;

    Future<({double labels, double room})> measure({required bool bold}) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(boldText: bold);
      await tester.pumpAndSettle();
      final labels = tester
          .renderObjectList<RenderParagraph>(
            find.descendant(of: menu, matching: find.byType(RichText)),
          )
          .fold(
            0.0,
            (sum, label) =>
                sum +
                label.getMaxIntrinsicWidth(double.infinity).ceilToDouble(),
          );
      return (labels: labels, room: tester.getSize(menu).width - labels);
    }

    final regular = await measure(bold: false);
    final bold = await measure(bold: true);
    expect(bold.labels, greaterThan(regular.labels));
    expect(bold.room, moreOrLessEquals(regular.room, epsilon: 0.5));
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}
