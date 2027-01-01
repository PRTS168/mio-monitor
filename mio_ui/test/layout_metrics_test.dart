import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/state/mio_store.dart';

void main() {
  testWidgets('shell gear and full-page back button use standard 44dp bar action size',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 28, bottom: 24);
    addTearDown(tester.view.reset);

    final store = MioStore();
    store.ready = true;
    store.isDemo = true;
    store.prefs = <String, dynamic>{
      ...MioStore.defaultPrefs(),
      'onboardDone': true,
      'glassQuality': 'off',
    };
    store.device = <String, dynamic>{
      'brand': 'nubia',
      'model': 'NX721J',
      'appVersion': '2.0.0',
    };
    store.agent = <String, dynamic>{
      'mode': 'monitoring',
      'root': false,
      'shizuku': true,
    };
    addTearDown(store.dispose);

    await tester.pumpWidget(MioApp(store: store));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final shellAction = find.byType(AppBarActionButton);
    expect(shellAction, findsWidgets);
    final gearRect = tester.getRect(shellAction.last);
    expect(gearRect.width, 44);
    expect(gearRect.height, 44);

    await tester.tap(shellAction.last);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('设置'), findsWidgets);
    final backRect = tester.getRect(find.byType(AppBarActionButton).first);
    expect(backRect.size, const Size(44, 44));
    expect(backRect.top, gearRect.top);
  });
}