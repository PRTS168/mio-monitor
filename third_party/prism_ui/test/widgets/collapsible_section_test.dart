import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/test_app.dart';

const _view = Size(400, 800);

void main() {
  void useView(WidgetTester tester) {
    tester.view.physicalSize = _view;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget buildGroups(
    Map<String, int> groups, {
    CollapsibleGroupsMemory? memory,
    String? initiallyOpen,
    ScrollController? controller,
    double pinned = 0,
    bool disableAnimations = false,
    bool segmented = false,
  }) {
    final labels = groups.keys.toList();
    return TestApp(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: disableAnimations),
          child: SegmentedListScope(
            segmented: segmented,
            child: Surface(
              child: CustomScrollView(
                controller: controller,
                slivers: [
                  PinnedHeaderSliver(child: SizedBox(height: pinned)),
                  SliverCollapsibleGroups(
                    memory: memory ?? CollapsibleGroupsMemory(),
                    groups: [
                      for (final MapEntry(key: label, value: count)
                          in groups.entries)
                        CollapsibleGroup(
                          key: label,
                          label: label,
                          value: '$count',
                          itemCount: count,
                          initiallyOpen: label == initiallyOpen,
                        ),
                    ],
                    itemBuilder: (_, group, index) => SizedBox(
                      height: 64,
                      child: Text('${labels[group]}$index'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder rowOf(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byType(DecorationListItem),
  );
  double topOf(WidgetTester tester, String label) =>
      tester.getTopLeft(rowOf(label)).dy;
  double bottomOf(WidgetTester tester, String label) =>
      tester.getBottomLeft(rowOf(label)).dy;

  // Where iOS 27's outline spring (stiffness 631.65, critically damped)
  // stands after [seconds] from rest.
  double spring(double seconds) {
    final omega = math.sqrt(631.65);
    return 1 - (1 + omega * seconds) * math.exp(-omega * seconds);
  }

  testWidgets('groups start folded as one run and open apart from it', (
    tester,
  ) async {
    useView(tester);
    await tester.pumpWidget(buildGroups({'a': 2, 'b': 2, 'c': 2}));
    expect(find.text('a0'), findsNothing);
    expect(topOf(tester, 'b'), bottomOf(tester, 'a'));
    expect(topOf(tester, 'c'), bottomOf(tester, 'b'));

    await tester.tap(find.text('b'));
    await tester.pumpAndSettle();
    expect(find.text('a0'), findsNothing);
    expect(topOf(tester, 'b'), bottomOf(tester, 'a') + 12);
    expect(tester.getTopLeft(find.text('b0')).dy, bottomOf(tester, 'b'));
    expect(topOf(tester, 'c'), tester.getTopLeft(find.text('b1')).dy + 64 + 12);

    await tester.tap(find.text('b'));
    await tester.pumpAndSettle();
    expect(find.text('b0'), findsNothing);
    expect(topOf(tester, 'b'), bottomOf(tester, 'a'));
  });

  testWidgets('a keyboard opens and folds a group', (tester) async {
    useView(tester);
    await tester.pumpWidget(buildGroups({'a': 3}));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('a0'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('a0'), findsNothing);
  });

  testWidgets('a header says whether its group is open', (tester) async {
    final semantics = tester.ensureSemantics();
    useView(tester);
    await tester.pumpWidget(buildGroups({'a': 3}));
    void expectExpanded(bool expanded) => expect(
      tester.getSemantics(find.text('a')),
      isSemantics(
        hasExpandedState: true,
        isExpanded: expanded,
        hasTapAction: true,
      ),
    );
    expectExpanded(false);

    await tester.tap(find.text('a'));
    await tester.pumpAndSettle();
    expectExpanded(true);
    semantics.dispose();
  });

  testWidgets('a group unfolds as one block from behind its header on the '
      'iOS outline spring, with the gaps beside it, and folds back the same '
      'way', (tester) async {
    useView(tester);
    await tester.pumpWidget(buildGroups({'z': 1, 'a': 40}));
    final header = find.text('a');
    await tester.tap(header);
    await tester.pumpAndSettle();
    final settled = [
      for (final entry in ['a0', 'a6']) tester.getTopLeft(find.text(entry)).dy,
    ];
    final gap = topOf(tester, 'a') - bottomOf(tester, 'z');
    expect(gap, 12);
    double opened() => (topOf(tester, 'a') - bottomOf(tester, 'z')) / gap;
    List<double> shifts() => [
      for (final (i, entry) in ['a0', 'a6'].indexed)
        tester.getTopLeft(find.text(entry)).dy - settled[i],
    ];
    double turns() => tester
        .widget<RotationTransition>(
          find.descendant(
            of: rowOf('a'),
            matching: find.byType(RotationTransition),
          ),
        )
        .turns
        .value;
    await tester.tap(header);
    await tester.pumpAndSettle();

    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(opened(), moreOrLessEquals(spring(0.05), epsilon: 1e-3));
    expect(
      turns(),
      moreOrLessEquals(-0.25 * (1 - spring(0.05)), epsilon: 1e-3),
    );
    final early = shifts();
    expect(early.first, lessThan(0));
    expect(early.last, moreOrLessEquals(early.first, epsilon: 1e-6));

    await tester.pump(const Duration(milliseconds: 310));
    expect(find.byType(SizeTransition), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 15));
    expect(find.byType(SizeTransition), findsNothing);
    expect(shifts(), [0, 0]);
    expect(turns(), 0);

    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(opened(), moreOrLessEquals(1 - spring(0.05), epsilon: 1e-3));
    await tester.pumpAndSettle();
    expect(find.text('a0'), findsNothing);
  });

  testWidgets('a tap during the motion turns it around at the speed it had', (
    tester,
  ) async {
    useView(tester);
    await tester.pumpWidget(buildGroups({'a': 40}));
    final header = find.text('a');
    double top() => tester.getTopLeft(find.text('a6')).dy;

    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final turning = top();
    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 8));
    expect(top(), greaterThan(turning));

    await tester.pumpAndSettle();
    expect(find.text('a6'), findsNothing);
  });

  testWidgets('entries keep their elements from the motion into the settled '
      'list and back', (tester) async {
    useView(tester);
    await tester.pumpWidget(buildGroups({'a': 40}));
    final header = find.text('a');
    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final unfolding = tester.element(find.text('a3'));

    await tester.pumpAndSettle();
    expect(tester.element(find.text('a3')), same(unfolding));

    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.element(find.text('a3')), same(unfolding));
  });

  testWidgets('with animations off a group opens and folds at once', (
    tester,
  ) async {
    useView(tester);
    await tester.pumpWidget(
      buildGroups({'z': 1, 'a': 40}, disableAnimations: true),
    );

    await tester.tap(find.text('a'));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.getTopLeft(find.text('a0')).dy, bottomOf(tester, 'a'));
    expect(topOf(tester, 'a'), bottomOf(tester, 'z') + 12);

    await tester.tap(find.text('a'));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('a0'), findsNothing);
  });

  for (final segmented in const [false, true]) {
    testWidgets('a header pins under the bar, and folding from there leaves it '
        'in place at the start of its group, segmented: $segmented', (
      tester,
    ) async {
      useView(tester);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        buildGroups(
          {'z': 1, 'a': 300, for (var i = 0; i < 30; i++) 'b$i': 1},
          initiallyOpen: 'a',
          controller: controller,
          pinned: 60,
          segmented: segmented,
        ),
      );
      final start = topOf(tester, 'a') - 60;
      controller.jumpTo(9000);
      await tester.pump();
      expect(topOf(tester, 'a'), 60);
      expect(find.text('a0'), findsNothing);

      await tester.tap(find.text('a'));
      await tester.pump();
      expect(controller.offset, start);
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(topOf(tester, 'a'), moreOrLessEquals(60));
      }
      expect(find.byType(SizeTransition), findsNothing);
      expect(find.text('a0'), findsNothing);
      expect(topOf(tester, 'a'), moreOrLessEquals(60));
      expect(topOf(tester, 'b0'), moreOrLessEquals(bottomOf(tester, 'a')));
    });
  }

  testWidgets('a memory gives a list built again its open groups', (
    tester,
  ) async {
    useView(tester);
    final memory = CollapsibleGroupsMemory();
    const groups = {'a': 2, 'b': 2};
    await tester.pumpWidget(
      buildGroups(groups, memory: memory, initiallyOpen: 'a'),
    );
    await tester.tap(find.text('a'));
    await tester.tap(find.text('b'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const TestApp(child: SizedBox()));
    await tester.pumpWidget(
      buildGroups(groups, memory: memory, initiallyOpen: 'a'),
    );
    expect(find.text('a0'), findsNothing);
    expect(find.text('b0'), findsOneWidget);
  });

  testWidgets('the motion does not start where it already stands', (
    tester,
  ) async {
    final controller = AnimationController(vsync: tester, value: 1);
    addTearDown(controller.dispose);
    final statuses = <AnimationStatus>[];
    controller.addStatusListener(statuses.add);

    UnfoldMotion.run(controller, open: true);
    expect(controller.isAnimating, isFalse);
    expect(statuses, isEmpty);

    UnfoldMotion.run(controller, open: false);
    expect(controller.isAnimating, isTrue);
    expect(statuses, [AnimationStatus.reverse]);
    controller.stop();
  });

  testWidgets('with animate off UnfoldMotion jumps to target without ticking', (
    tester,
  ) async {
    final controller = AnimationController(vsync: tester, value: 1);
    addTearDown(controller.dispose);

    UnfoldMotion.run(controller, open: false, animate: false);
    expect(controller.value, 0);
    expect(controller.isAnimating, isFalse);

    UnfoldMotion.run(controller, open: true, animate: false);
    expect(controller.value, 1);
    expect(controller.isAnimating, isFalse);
  });

  testWidgets(
    'removing a group while it unfolds drops its controller cleanly',
    (tester) async {
      useView(tester);
      final memory = CollapsibleGroupsMemory();
      await tester.pumpWidget(buildGroups({'a': 2, 'b': 2}, memory: memory));
      await tester.tap(find.text('b'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(buildGroups({'a': 2}, memory: memory));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('b0'), findsNothing);
    },
  );

  testWidgets('a group stays open as the groups around it move', (
    tester,
  ) async {
    useView(tester);
    final memory = CollapsibleGroupsMemory();
    await tester.pumpWidget(buildGroups({'a': 2, 'b': 2}, memory: memory));
    await tester.tap(find.text('b'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      buildGroups({'c': 2, 'b': 2, 'a': 2}, memory: memory),
    );
    expect(find.text('b1'), findsOneWidget);
    expect(find.text('c0'), findsNothing);
    expect(find.text('a0'), findsNothing);

    await tester.tap(find.text('a'));
    await tester.pumpAndSettle();
    expect(find.text('a0'), findsOneWidget);
    expect(find.text('c0'), findsNothing);
  });

  testWidgets('builds only the entries in view, open or unfolding', (
    tester,
  ) async {
    useView(tester);
    await tester.pumpWidget(buildGroups({'a': 1000}));
    await tester.tap(find.text('a'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('a0'), findsOneWidget);
    expect(find.text('a20'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('a0'), findsOneWidget);
    expect(find.text('a20'), findsNothing);
  });

  testWidgets('a frame of the motion rebuilds the moving header and the rows '
      'beside it, and no entry', (tester) async {
    useView(tester);
    await tester.pumpWidget(
      buildGroups({for (final label in 'uvwxyz'.split('')) label: 40}),
    );
    await tester.tap(find.text('w'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));

    final rows = <String>{};
    var texts = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is ItemPositionProvider) {
        final label = find.descendant(
          of: find.byElementPredicate((other) => other == element),
          matching: find.byType(Text),
        );
        rows.add(tester.widget<Text>(label.first).data!);
      }
      if (element.widget is Text) {
        texts++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await tester.pump(const Duration(milliseconds: 16));
    debugOnRebuildDirtyWidget = null;

    expect(rows, {'v', 'w', 'x'});
    expect(texts, 0);
  });

  for (final segmented in const [false, true]) {
    testWidgets('the corners beside an opening group round along with the '
        'motion, segmented: $segmented', (tester) async {
      useView(tester);
      await tester.pumpWidget(
        buildGroups({'a': 2, 'b': 2, 'c': 2, 'd': 2}, segmented: segmented),
      );
      final between = segmented ? AppCorner.listGroup / 4 : 0.0;
      (double, double) cornersOf(String label) {
        final card = tester.widget<Card>(
          find.descendant(of: rowOf(label), matching: find.byType(Card)),
        );
        final radius =
            (card.shape! as RoundedSuperellipseBorder).borderRadius
                as BorderRadius;
        return (radius.topLeft.x, radius.bottomLeft.x);
      }

      const end = AppCorner.listGroup;
      expect(cornersOf('a'), (end, between));
      expect(cornersOf('b'), (between, between));

      await tester.tap(find.text('b'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final partway = between + (end - between) * spring(0.05);
      expect(cornersOf('a').$2, moreOrLessEquals(partway, epsilon: 0.05));
      expect(cornersOf('b').$1, moreOrLessEquals(partway, epsilon: 0.05));
      expect(cornersOf('c').$1, moreOrLessEquals(partway, epsilon: 0.05));
      expect(cornersOf('d'), (between, end));

      await tester.pumpAndSettle();
      expect(cornersOf('a'), (end, end));
      expect(cornersOf('b'), (end, between));
      expect(cornersOf('c'), (end, between));
    });
  }
}
