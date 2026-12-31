import 'dart:ui' as ui;

import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';

typedef _Painted = ({int? imageWidth, Rect? glyphs, Color? fill});

const _frame = Duration(milliseconds: 16);

final _menu = AppBarActionButton(
  data: IconButtonData(
    glyph: Glyphs.search,
    onPressed: null,
    menuItems: () => [PopupMenuItem(label: 'one', onPressed: () {})],
  ),
);

AppBarActionButton _plain(Glyph glyph) => AppBarActionButton(
  data: IconButtonData(glyph: glyph, onPressed: () {}),
);

void main() {
  final morph = find.byWidgetPredicate(
    (widget) => widget.runtimeType.toString() == '_PopupMorph',
  );
  final group = find.byType(TonalButtonGroup);

  /// [bar] builds the same bar after what changes under the open menu too.
  Future<ValueNotifier<bool>> pumpBar(
    WidgetTester tester,
    Widget Function(bool changed) bar,
  ) async {
    final changed = ValueNotifier(false);
    addTearDown(changed.dispose);
    await tester.pumpWidget(
      TestApp(
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ValueListenableBuilder(
              valueListenable: changed,
              builder: (_, value, _) => bar(value),
            ),
          ),
        ),
      ),
    );
    return changed;
  }

  bool shows(WidgetTester tester, Glyph glyph) => tester
      .widgetList<Opacity>(
        find.ancestor(of: find.byGlyph(glyph), matching: find.byType(Opacity)),
      )
      .every((widget) => widget.opacity > 0);

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byGlyph(Glyphs.search));
    await tester.pumpAndSettle();
    expect(find.text('one'), findsOneWidget);
  }

  /// The glyphs and the fill the menu paints now, in global coordinates.
  _Painted painted(WidgetTester tester) {
    ui.Image? image;
    Rect? glyphs;
    Color? fill;
    final origin = tester.getTopLeft(morph);
    expect(
      tester.renderObject(morph),
      paints..everything((method, arguments) {
        if (method == #drawImageRect) {
          image = arguments[0] as ui.Image;
          glyphs = (arguments[2] as Rect).shift(origin);
        } else if (method == #drawPath) {
          fill = (arguments[1] as Paint).color;
        }
        return true;
      }),
    );
    return (imageWidth: image?.width, glyphs: glyphs, fill: fill);
  }

  /// What each frame paints as the menu closes.
  Future<List<_Painted>> close(WidgetTester tester) async {
    final frames = <_Painted>[];
    await tester.tapAt(const Offset(10, 500));
    await tester.pump();
    while (morph.evaluate().isNotEmpty) {
      frames.add(painted(tester));
      await tester.pump(_frame);
    }
    return frames;
  }

  for (final (place, children) in [
    ('first', [_menu, _plain(Glyphs.check)]),
    ('last', [_plain(Glyphs.check), _menu]),
  ]) {
    testWidgets('a menu of the $place button takes the whole group along', (
      tester,
    ) async {
      await pumpBar(tester, (_) => TonalButtonGroup(children: children));

      await openMenu(tester);

      expect(shows(tester, Glyphs.search), isFalse);
      expect(shows(tester, Glyphs.check), isFalse);
      expect(
        tester.getRect(find.byType(PopupMenuCard)).right,
        moreOrLessEquals(tester.getRect(group).right),
      );

      await close(tester);

      expect(shows(tester, Glyphs.search), isTrue);
      expect(shows(tester, Glyphs.check), isTrue);
    });
  }

  testWidgets('the glyphs of a group stay in place as its menu opens', (
    tester,
  ) async {
    await pumpBar(
      tester,
      (_) => TonalButtonGroup(children: [_plain(Glyphs.check), _menu]),
    );
    final rest = tester.getRect(group);
    await tester.tap(find.byGlyph(Glyphs.search));
    await tester.pump();

    final glyphs = <Rect>[];
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(_frame);
      if (painted(tester).glyphs case final rect?) {
        glyphs.add(rect);
      }
    }

    expect(glyphs, isNotEmpty);
    expect(glyphs, everyElement(rectMoreOrLessEquals(rest)));
    await tester.pumpAndSettle();
  });

  testWidgets('a menu of a lone button leaves its neighbor in place', (
    tester,
  ) async {
    await pumpBar(
      tester,
      (_) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [_menu, _plain(Glyphs.check)],
      ),
    );

    await openMenu(tester);
    expect(shows(tester, Glyphs.search), isFalse);
    expect(shows(tester, Glyphs.check), isTrue);

    await close(tester);
    expect(shows(tester, Glyphs.search), isTrue);
  });

  testWidgets('a group leaves the surface it shares while its menu is open', (
    tester,
  ) async {
    await pumpBar(
      tester,
      (_) => GooSurface(
        color: Colors.white,
        child: TonalButtonGroup(children: [_menu, _plain(Glyphs.check)]),
      ),
    );
    final surface = tester.renderObject(find.byType(GooSurface));
    expect(surface, paints..path(color: Colors.white));

    await openMenu(tester);
    expect(surface, isNot(paints..path(color: Colors.white)));

    await close(tester);
    expect(surface, paints..path(color: Colors.white));
  });

  for (final (name, button) in [
    ('group', TonalButtonGroup(children: [_menu, _plain(Glyphs.check)])),
    ('button', _menu),
  ]) {
    testWidgets('a menu returns to where its $name has moved', (tester) async {
      final moved = await pumpBar(
        tester,
        (moved) => Padding(
          padding: EdgeInsets.only(right: moved ? 60 : 0),
          child: button,
        ),
      );
      final target = find.byType(
        name == 'group' ? TonalButtonGroup : PopupAnchor,
      );
      await openMenu(tester);
      moved.value = true;
      await tester.pump();

      final frames = await close(tester);

      expect(
        frames.last.glyphs!.center,
        offsetMoreOrLessEquals(tester.getCenter(target), epsilon: 2),
      );
    });
  }

  testWidgets('a menu returns into its group as that now looks', (
    tester,
  ) async {
    final grown = await pumpBar(
      tester,
      (grown) => TonalButtonGroup(
        children: [_menu, _plain(Glyphs.check), if (grown) _plain(Glyphs.sort)],
      ),
    );
    await openMenu(tester);
    grown.value = true;
    await tester.pump();

    final frames = await close(tester);

    expect(
      frames.last.imageWidth,
      moreOrLessEquals(
        tester.getSize(group).width * tester.view.devicePixelRatio,
        epsilon: 1,
      ),
    );
    expect(frames.last.glyphs!.width, tester.getSize(group).width);
  });

  testWidgets('a menu dissolves once its group has given way to a button', (
    tester,
  ) async {
    final alone = await pumpBar(
      tester,
      (alone) => alone
          ? ElasticPress(child: _menu)
          : TonalButtonGroup(children: [_menu, _plain(Glyphs.check)]),
    );
    await openMenu(tester);
    alone.value = true;
    await tester.pump();
    expect(shows(tester, Glyphs.search), isTrue);

    final frames = await close(tester);

    expect(frames.map((frame) => frame.glyphs), everyElement(isNull));
    await openMenu(tester);
    await close(tester);
  });

  testWidgets('a section header menu leaves no base behind', (tester) async {
    await pumpBar(
      tester,
      (_) => SizedBox(
        width: 300,
        child: ListHeader(title: 'title', actions: [_menu.data]),
      ),
    );
    await openMenu(tester);
    final surface = tester
        .widget<PopupMenuCard>(find.byType(PopupMenuCard))
        .fill;

    final fills = [for (final frame in await close(tester)) ?frame.fill];

    expect(fills.last.a, lessThan(0.05));
    for (final fill in fills) {
      expect(fill.withValues(alpha: 1), isSameColorAs(surface));
    }
  });
}
