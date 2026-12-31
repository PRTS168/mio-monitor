import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

void main() {
  testWidgets('a screen reader ticks a checkbox', (tester) async {
    final semantics = tester.ensureSemantics();
    final changes = <bool?>[];
    await tester.pumpWidget(
      TestApp(
        child: Center(child: Checkbox(value: false, onChanged: changes.add)),
      ),
    );

    final box = find.semantics.byFlag(SemanticsFlag.hasCheckedState);
    expect(box, findsOne);
    tester.semantics.tap(box);
    await tester.pumpAndSettle();

    expect(changes, [true]);
    semantics.dispose();
  });

  testWidgets(
    'a screen reader unfolds the labels an edit menu has no room '
    'for',
    (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(180, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TextEditingController(text: 'alpha beta');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        TestApp(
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
      await tester.tap(find.byType(TextField));
      await tester.pump(kDoubleTapMinTime);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.text('Select all'), findsNothing);

      tester.semantics.tap(find.semantics.byLabel('More'));
      await tester.pumpAndSettle();

      expect(find.text('Select all'), findsOneWidget);
      semantics.dispose();
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
