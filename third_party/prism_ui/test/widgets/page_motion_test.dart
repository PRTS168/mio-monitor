import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/test_app.dart';

const _red = Color(0xFFFF0000);
const _green = Color(0xFF00FF00);
const _blue = Color(0xFF0000FF);
const _clearTint = Color(0x40FFFFFF);
const _top = ValueKey('top');

Widget _app(Widget child, {bool enabled = true}) => HostApp(
  home: LiquidGlassScope(
    enabled: true,
    quality: LiquidGlassQuality.ultra,
    child: LiquidGlassHost(enabled: enabled, child: child),
  ),
);

List<Widget> _stripes() => [
  const Positioned.fill(child: ColoredBox(color: Colors.white)),
  for (var stripe = 0; stripe < 56; stripe++)
    Positioned(
      left: stripe * 14.3,
      top: stripe.isEven ? 0 : 40,
      width: 5 + stripe % 4 * 2.5,
      bottom: 0,
      child: ColoredBox(color: [_red, _green, _blue][stripe % 3]),
    ),
  for (var stripe = 0; stripe < 40; stripe++)
    Positioned(
      left: 0,
      top: stripe * 15.7,
      right: stripe.isEven ? 0 : 90,
      height: 4,
      child: const ColoredBox(color: Color(0xB3000000)),
    ),
];

Widget _pane(Rect rect, {required LiquidGlassStyle style}) =>
    Positioned.fromRect(
      rect: rect,
      child: LiquidGlass(style: style),
    );

LiquidGlassCapture _capture() => LiquidGlassDebug.lastCapture!;

Future<Color> _pixelAt(WidgetTester tester, Offset point) async {
  final size = tester.view.physicalSize;
  final pixel = point * tester.view.devicePixelRatio;
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  final bytes = await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & size);
    return image.toByteData();
  });
  final offset = (pixel.dy.floor() * size.width.toInt() + pixel.dx.floor()) * 4;
  final [r, g, b, a] = bytes!.buffer.asUint8List(offset, 4);
  return Color.fromARGB(a, r, g, b);
}

void main() {
  testWidgets('glass turns plain while pages move and eases back', (
    tester,
  ) async {
    const button = Rect.fromLTWH(20, 20, 60, 60);
    const dock = Rect.fromLTWH(20, 300, 300, 60);
    await tester.pumpWidget(
      _app(
        Stack(
          children: [
            ..._stripes(),
            _pane(button, style: const LiquidGlassStyle(tint: _clearTint)),
            _pane(
              dock,
              style: const LiquidGlassStyle(
                tint: _clearTint,
                blur: 0,
                haze: 0.7,
                hazeBlur: 15,
              ),
            ),
          ],
        ),
      ),
    );
    Set<Rect> captured() => {for (final pane in _capture().panes) pane.pane};
    expect(captured(), {button, dock});
    final detailed = _capture().panes.last.scale;

    final motion = LiquidGlassHost.motionOf(
      tester.element(find.byType(LiquidGlass).first),
    )!;
    final mover = Object();
    motion.start(mover);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(captured(), {button, dock});
    await tester.pump(const Duration(milliseconds: 40));
    expect(captured(), {dock});
    expect(_capture().panes.single.scale, lessThan(detailed));

    motion.stop(mover);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(captured(), {button, dock});
    await tester.pumpAndSettle();
    expect(captured(), {button, dock});
    expect(_capture().panes.last.scale, detailed);
  });

  testWidgets('glass stays plain until the lens of a bar has landed', (
    tester,
  ) async {
    const button = Rect.fromLTWH(20, 20, 60, 60);
    var selected = 0;
    var ticking = true;
    late StateSetter update;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (_, setState) {
            update = setState;
            return Stack(
              children: [
                ..._stripes(),
                _pane(button, style: const LiquidGlassStyle(tint: _clearTint)),
                Positioned(
                  left: 20,
                  top: 300,
                  width: 400,
                  height: 62,
                  child: TickerMode(
                    enabled: ticking,
                    child: FloatingNavigationBar(
                      destinations: const [
                        NavigationDestination(
                          glyph: Glyphs.close,
                          label: 'One',
                        ),
                        NavigationDestination(
                          glyph: Glyphs.check,
                          label: 'Two',
                        ),
                      ],
                      selectedIndex: selected,
                      onSelected: (index) => setState(() => selected = index),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    bool detailed() => _capture().panes.any((pane) => pane.pane == button);
    final resting = _capture().panes.length;
    final motion = LiquidGlassHost.motionOf(
      tester.element(find.byType(LiquidGlass).first),
    )!;
    final mover = Object();
    Future<void> pump(int frames) async {
      for (var frame = 0; frame < frames; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<TestGesture> press(String label) =>
        tester.startGesture(tester.getCenter(find.text(label).first));
    Future<void> switchTo(String label) async {
      final tap = await press(label);
      await pump(3);
      await tap.up();
      motion.start(mover);
      await pump(6);
      motion.stop(mover);
      await pump(2);
    }

    final still = await press('One');
    await pump(3);
    await still.up();
    await pump(3);
    expect(detailed(), isTrue);
    await tester.pumpAndSettle();

    await switchTo('Two');
    expect(detailed(), isFalse);
    var frames = 0;
    while (!detailed()) {
      expect(frames++, lessThan(90));
      await pump(1);
    }
    expect(_capture().panes.length, resting);
    await tester.pumpAndSettle();

    await switchTo('One');
    await switchTo('Two');
    expect(detailed(), isFalse);
    await tester.pumpAndSettle();
    expect(detailed(), isTrue);

    await switchTo('One');
    expect(detailed(), isFalse);
    final drag = await press('One');
    await drag.moveBy(const Offset(40, 0));
    await pump(3);
    expect(detailed(), isTrue);
    await drag.up();
    await tester.pumpAndSettle();

    await switchTo('One');
    await switchTo('Two');
    expect(detailed(), isFalse);
    update(() => ticking = false);
    await pump(3);
    expect(detailed(), isTrue);
  });

  testWidgets('a host turned off takes no moving pages', (tester) async {
    const child = Key('child');
    LiquidGlassMotion? motion() =>
        LiquidGlassHost.motionOf(tester.element(find.byKey(child)));

    await tester.pumpWidget(_app(const SizedBox(key: child)));
    expect(motion(), isNotNull);
    await tester.pumpWidget(_app(const SizedBox(key: child), enabled: false));
    expect(motion(), isNull);
  });

  testWidgets('a leaving page keeps its corners in its snapshot', (
    tester,
  ) async {
    final navKey = GlobalKey<NavigatorState>();
    const size = Size(412, 892);
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
    const below = Color(0xFF00FF00);
    const above = Color(0xFF0000FF);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: size,
          devicePixelRatio: 2,
          displayCornerRadii: BorderRadius.all(Radius.circular(40)),
        ),
        child: HostApp(
          navigatorKey: navKey,
          home: const ColoredBox(color: below, child: SizedBox.expand()),
        ),
      ),
    );
    navKey.currentState!.push(
      CardPageRoute<void>(
        builder: (_) => const ColoredBox(
          color: above,
          child: SizedBox.expand(key: _top),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> expectCorners() async {
      final left = tester.getTopLeft(find.byKey(_top)).dx;
      expect(left, inInclusiveRange(20, size.width - 80));
      expect(
        tester.layers.whereType<ClipRSuperellipseLayer>().where(
          (layer) => layer.clipRSuperellipse!.right > size.width,
        ),
        isEmpty,
      );
      for (final y in [2.0, size.height - 2]) {
        final corner = await _pixelAt(tester, Offset(left + 2, y));
        expect(corner.b, lessThan(0.1));
        expect(corner.g, greaterThan(0.7));
        expect(await _pixelAt(tester, Offset(left + 75, y)), above);
      }
      expect(await _pixelAt(tester, Offset(left + 2, size.height / 2)), above);
    }

    final gesture = await tester.startGesture(const Offset(100, 300));
    await gesture.moveBy(const Offset(31, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(100, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 100));
    await expectCorners();
    await gesture.moveBy(const Offset(230, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.layers.whereType<ClipRSuperellipseLayer>(), isEmpty);
    for (final y in [1.0, size.height - 1]) {
      expect((await _pixelAt(tester, Offset(1, y))).b, greaterThan(0.5));
      expect((await _pixelAt(tester, Offset(75, y))).b, lessThan(0.1));
    }
    final beside = await _pixelAt(tester, Offset(1, size.height / 2));
    expect(beside.b, lessThan(0.1));
    await gesture.moveBy(const Offset(-355, 0));
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(await _pixelAt(tester, const Offset(2, 2)), above);

    navKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await expectCorners();
    await tester.pumpAndSettle();
    expect(find.byKey(_top), findsNothing);
  });
}
