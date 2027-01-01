import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_ambient_background.dart';
import 'package:prism_ui/prism_ui.dart';

import 'support/fake_bridge.dart';

Future<List<int>> renderAmbient(
  ColorScheme scheme,
  String glow, {
  bool pureBlack = false,
}) async {
  final recorder = ui.PictureRecorder();
  MioAmbientPainter(
    colorScheme: scheme,
    glow: glow,
    pureBlack: pureBlack,
  ).paint(Canvas(recorder), const Size(120, 200));
  final picture = recorder.endRecording();
  final image = await picture.toImage(120, 200);
  try {
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return bytes.buffer.asUint8List().toList();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

Widget ambientFlowHost({
  bool flow = true,
  bool reduceMotion = false,
  bool tickers = true,
  bool pageActive = true,
  String glow = 'rich',
  bool pureBlack = false,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: TickerMode(
      enabled: tickers,
      child: PageActivityScope(
        isActive: pageActive,
        child: Center(
          child: SizedBox(
            width: 320,
            height: 600,
            child: MioAmbientPaint(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF2B6CB0),
                brightness: Brightness.dark,
              ),
              glow: glow,
              pureBlack: pureBlack,
              flow: flow,
            ),
          ),
        ),
      ),
    ),
  ),
);

Finder ambientSpot(int index) => find.byWidgetPredicate(
  (widget) =>
      widget is CustomPaint &&
      widget.painter is MioAmbientPainter &&
      (widget.painter! as MioAmbientPainter).spot == index,
);

Offset ambientOffset(WidgetTester tester, [int index = 0]) {
  final transform = tester.widget<Transform>(
    find
        .ancestor(of: ambientSpot(index), matching: find.byType(Transform))
        .first,
  );
  final offset = transform.transform.getTranslation();
  return Offset(offset.x, offset.y);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final brightness in Brightness.values) {
    test('glow levels visibly change the $brightness background', () async {
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF2B6CB0),
        brightness: brightness,
      );
      final off = await renderAmbient(scheme, 'off');
      final soft = await renderAmbient(scheme, 'soft');
      final rich = await renderAmbient(scheme, 'rich');
      // Measure a real rendered pixel near the primary wash, not just config.
      const pixel = (20 * 120 + 3) * 4;
      int distance(List<int> a, List<int> b) =>
          (a[pixel] - b[pixel]).abs() +
          (a[pixel + 1] - b[pixel + 1]).abs() +
          (a[pixel + 2] - b[pixel + 2]).abs();
      expect(distance(off, soft), greaterThan(5));
      expect(distance(off, rich), greaterThan(distance(off, soft)));
      expect(soft[pixel + 3], 255);
      expect(rich[pixel + 3], 255);
    });
  }

  test(
    'OLED dark remains black and light appearance retains its glow',
    () async {
      final dark = ColorScheme.fromSeed(
        seedColor: const Color(0xFF6750A4),
        brightness: Brightness.dark,
      );
      final black = await renderAmbient(dark, 'rich', pureBlack: true);
      for (var i = 0; i < black.length; i += 4) {
        expect(black.sublist(i, i + 4), [0, 0, 0, 255]);
      }
      final light = ColorScheme.fromSeed(
        seedColor: const Color(0xFF6750A4),
        brightness: Brightness.light,
      );
      expect(
        await renderAmbient(light, 'soft', pureBlack: true),
        await renderAmbient(light, 'soft'),
      );
    },
  );

  test('rendered colors follow both seed and color style', () async {
    ColorScheme scheme(Color seed, ColorStyle style) => ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
      style: style,
    );
    final blue = await renderAmbient(
      scheme(const Color(0xFF2B6CB0), ColorStyle.soft),
      'rich',
    );
    final red = await renderAmbient(
      scheme(const Color(0xFF9A4057), ColorStyle.soft),
      'rich',
    );
    final monochrome = await renderAmbient(
      scheme(const Color(0xFF2B6CB0), ColorStyle.monochrome),
      'rich',
    );
    expect(blue, isNot(equals(red)));
    expect(blue, isNot(equals(monochrome)));
  });

  testWidgets('telemetry updates reuse the background picture and allow taps', (
    tester,
  ) async {
    final bridge = FakeBridge();
    final store = MioStore(bridge: bridge);
    addTearDown(store.dispose);
    await store.init();
    await store.setPref('onboardDone', true);
    await tester.pumpWidget(MioApp(store: store));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    final background = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is MioAmbientPainter,
    );
    expect(background, findsOneWidget);
    final render = tester.renderObject<RenderCustomPaint>(background);
    final layer =
        (render.parent! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final picture = layer.firstChild;
    expect(picture, isNotNull);
    for (var i = 1; i <= 5; i++) {
      bridge.emit('frame', {
        'ts': i + 1,
        'battery': {'tempC': 30 + i},
      });
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(store.frameTick, greaterThanOrEqualTo(6));
    expect(identical(layer.firstChild, picture), isTrue);
    await tester.tap(find.byTooltip('设置').last);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 180));
    }
    expect(find.text('主题与外观'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('flow moves cached glow layers without recording new pictures', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(ambientFlowHost());
    await tester.pump();
    final before = [for (var i = 0; i < 3; i++) ambientOffset(tester, i)];
    final layers = <OffsetLayer>[];
    final pictures = <Layer?>[];
    for (var i = 0; i < 3; i++) {
      final render = tester.renderObject<RenderCustomPaint>(ambientSpot(i));
      final layer =
          (render.parent! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
      layers.add(layer);
      pictures.add(layer.firstChild);
      expect(layer.firstChild, isNotNull);
    }
    await tester.pump(const Duration(seconds: 6));
    for (var i = 0; i < 3; i++) {
      expect(ambientOffset(tester, i), isNot(before[i]));
      expect(identical(layers[i].firstChild, pictures[i]), isTrue);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduce motion and inactive scopes freeze and resume the flow', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(ambientFlowHost());
    await tester.pump();
    for (final gate in ['reduceMotion', 'tickers', 'pageActive']) {
      await tester.pumpWidget(
        ambientFlowHost(
          reduceMotion: gate == 'reduceMotion',
          tickers: gate != 'tickers',
          pageActive: gate != 'pageActive',
        ),
      );
      await tester.pump();
      final frozen = ambientOffset(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(ambientOffset(tester), frozen, reason: gate);
      expect(tester.binding.transientCallbackCount, 0, reason: gate);
      await tester.pumpWidget(ambientFlowHost());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(ambientOffset(tester), isNot(frozen), reason: gate);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('background lifecycle pauses flow until the app resumes', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await tester.pumpWidget(ambientFlowHost());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    final frozen = ambientOffset(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(ambientOffset(tester), frozen);
    expect(tester.binding.transientCallbackCount, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(ambientOffset(tester), isNot(frozen));
    expect(tester.takeException(), isNull);
  });

  testWidgets('off, OLED black and the static preference schedule no flow', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (final host in [
      ambientFlowHost(glow: 'off'),
      ambientFlowHost(pureBlack: true),
      ambientFlowHost(flow: false),
    ]) {
      await tester.pumpWidget(host);
      await tester.pump();
      expect(ambientSpot(0), findsNothing);
      expect(ambientSpot(1), findsNothing);
      expect(ambientSpot(2), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.binding.transientCallbackCount, 0);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a covered route pauses flow and popping resumes it', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: Navigator(
            key: navigator,
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => ambientFlowHost(),
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final covered = navigator.currentState!.push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) => const SizedBox.expand(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
    await tester.pump();
    await tester.pump();
    final frozen = ambientOffset(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(ambientOffset(tester), frozen);
    expect(tester.binding.transientCallbackCount, 0);
    navigator.currentState!.pop();
    await tester.pump();
    await covered;
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(ambientOffset(tester), isNot(frozen));
    expect(tester.takeException(), isNull);
  });
}
