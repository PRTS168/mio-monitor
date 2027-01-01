import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/pages/theme_page.dart';
import 'package:mio_ui/pages/settings_page.dart';

void main() {
  testWidgets('MioListItem.open zoom expands secondary page and pops back cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = MioStore();
    store.ready = true;
    store.isDemo = true;
    store.prefs = <String, dynamic>{
      ...MioStore.defaultPrefs(),
      'onboardDone': true,
      'glassQuality': 'ultra',
    };
    store.device = <String, dynamic>{'brand': 'nubia', 'model': 'NX721J', 'appVersion': '2.0.0'};
    store.agent = <String, dynamic>{'mode': 'monitoring'};
    addTearDown(store.dispose);

    await tester.pumpWidget(MioApp(store: store));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    await tester.tap(find.byType(AppBarActionButton).last);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('主题与外观'), findsOneWidget);

    await tester.tap(find.text('主题与外观'));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ThemePage), findsOneWidget);

    // Find the Navigator belonging to the zoom route and pop it
    final backBtns = find.byType(AppBarActionButton);
    await tester.tap(backBtns.first);
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ThemePage), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);
  });
}