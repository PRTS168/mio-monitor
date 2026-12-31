import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/list_text.dart';
import 'package:prism_ui/metrics.dart';
import 'package:prism_ui/typography.dart';

typedef _TextMeasureKey = (String?, TextStyle?, int?, TextDirection?);

class Measure {
  static const _textMeasureCacheLimit = 512;

  final TextScaler _textScaler;
  final bool _boldText;
  final BuildContext context;
  final Map<_TextMeasureKey, Size> _textSizeCache = {};

  Measure.of(this.context, double textScaleFactor)
    : _textScaler = TextScaler.linear(textScaleFactor),
      _boldText = MediaQuery.boldTextOf(context);

  Size computeTextSize(Text text) {
    final key = (text.data, text.style, text.maxLines, text.textDirection);
    if (_textSizeCache[key] case final size?) {
      return size;
    }
    if (_textSizeCache.length >= _textMeasureCacheLimit) {
      _textSizeCache.clear();
    }
    final painter = TextPainter(
      text: TextSpan(
        text: text.data,
        style: drawnTextStyle(text.style, boldText: _boldText),
      ),
      maxLines: text.maxLines,
      textScaler: _textScaler,
      ellipsis: '...',
      locale: Localizations.localeOf(context),
      textDirection: text.textDirection ?? TextDirection.ltr,
    );
    try {
      painter.layout();
      return _textSizeCache[key] = painter.size;
    } finally {
      painter.dispose();
    }
  }

  final Map<AppTextStyle, double> _textHeights = {};

  double textHeight(AppTextStyle style) => _textHeights[style] ??=
      computeTextSize(Text('X', style: style.of(context))).height;
}

/// About how tall a row of two lines stands, for a list's
/// `estimatedItemExtent`; the row itself stands by its content.
double estimatedListRowExtentOf(
  BuildContext context, {
  double verticalPadding = listTwoLineRowVerticalPadding,
  double leadingHeight = 0,
}) {
  final measure = MeasureScope.of(context);
  final text = ListTextScope.of(context);
  return math.max(
        leadingHeight,
        measure.textHeight(text.title) + measure.textHeight(text.subtitle),
      ) +
      2 * verticalPadding;
}

class MeasureScope extends InheritedWidget {
  const MeasureScope({super.key, required this.measure, required super.child});

  final Measure measure;

  static Measure of(BuildContext context, {bool listen = true}) {
    final scope = listen
        ? context.dependOnInheritedWidgetOfExactType<MeasureScope>()
        : context.getInheritedWidgetOfExactType<MeasureScope>();
    assert(scope != null, 'No MeasureScope found above $context.');
    return scope!.measure;
  }

  @override
  bool updateShouldNotify(MeasureScope oldWidget) =>
      measure != oldWidget.measure;
}
