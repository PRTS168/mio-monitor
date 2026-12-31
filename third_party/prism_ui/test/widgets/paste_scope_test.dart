import 'package:prism_ui/prism_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

void main() {
  for (final canPaste in [true, false]) {
    testWidgets(
      canPaste
          ? 'a field offers to paste'
          : 'a field that cannot paste offers the rest, and no empty menu',
      (tester) async {
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async =>
              call.method == 'Clipboard.hasStrings' ? {'value': true} : null,
        );
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        final controller = TextEditingController(text: 'alpha beta');
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          PasteScope(
            canPaste: canPaste,
            child: TestApp(
              child: HostScaffold(
                body: Center(
                  child: SizedBox(
                    width: 300,
                    child: TextField(controller: controller),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final paste = canPaste ? findsOneWidget : findsNothing;

        await tester.tap(field);
        await tester.pump(kDoubleTapMinTime);
        await tester.tap(field);
        await tester.pumpAndSettle();
        for (final label in ['Cut', 'Copy', 'Select all']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('Paste'), paste);

        tester
            .state<EditableTextState>(find.byType(EditableText))
            .hideToolbar();
        controller.clear();
        await tester.pumpAndSettle();
        await tester.longPress(field);
        await tester.pumpAndSettle();
        expect(find.text('Paste'), paste);
        expect(ModalRoute.of(tester.element(field))!.isCurrent, !canPaste);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }
}
