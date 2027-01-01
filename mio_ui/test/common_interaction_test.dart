import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/app.dart';
import 'package:mio_ui/state/mio_store.dart';
import 'package:mio_ui/ui/mio_list_item.dart';
import 'package:mio_ui/ui/mio_overlays.dart';
import 'package:mio_ui/ui/mio_widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'support/fake_bridge.dart';

Future<void> settleCommon(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> openCommon(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MioStore(bridge: FakeBridge());
  addTearDown(store.dispose);
  await store.init();
  await tester.pumpWidget(MioApp(store: store));
  await settleCommon(tester);
  mioPushFullPage(
    MioPageScaffold(title: '交互测试', store: store, children: [child]),
  );
  await settleCommon(tester);
}

void main() {
  testWidgets(
    'rapid input taps open one dialog and unchanged input does not save',
    (tester) async {
      final saved = <String?>[];
      await openCommon(
        tester,
        MioListItem.input(
          title: const Text('设备别名'),
          dialogTitle: '修改别名',
          value: '原名称',
          onChanged: saved.add,
        ),
      );
      await tester.tap(find.text('设备别名'));
      await tester.tap(find.text('设备别名'));
      await settleCommon(tester);
      expect(find.byType(InputDialog), findsOneWidget);
      final dialogContext = tester.element(find.byType(InputDialog));
      await tester.tap(find.text(UiLocalizations.of(dialogContext).submit));
      await settleCommon(tester);
      expect(saved, isEmpty);
      expect(find.byType(InputDialog), findsNothing);
      expect(find.text('交互测试'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('changed input is saved once after dialog acceptance', (
    tester,
  ) async {
    final saved = <String?>[];
    await openCommon(
      tester,
      MioListItem.input(
        title: const Text('设备别名'),
        dialogTitle: '修改别名',
        value: '原名称',
        onChanged: saved.add,
      ),
    );
    await tester.tap(find.text('设备别名'));
    await settleCommon(tester);
    await tester.enterText(find.byType(EditableText).last, '新名称');
    final dialogContext = tester.element(find.byType(InputDialog));
    await tester.tap(find.text(UiLocalizations.of(dialogContext).submit));
    await settleCommon(tester);
    expect(saved, ['新名称']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('removed input source never receives a late dialog result', (
    tester,
  ) async {
    final saved = <String?>[];
    final visible = ValueNotifier<bool>(true);
    addTearDown(visible.dispose);
    await openCommon(
      tester,
      ValueListenableBuilder<bool>(
        valueListenable: visible,
        builder: (context, show, child) => show
            ? MioListItem.input(
                title: const Text('设备别名'),
                dialogTitle: '修改别名',
                value: '原名称',
                onChanged: saved.add,
              )
            : const Text('输入项已移除'),
      ),
    );
    await tester.tap(find.text('设备别名'));
    await settleCommon(tester);
    visible.value = false;
    await tester.pump();
    final dialogContext = tester.element(find.byType(InputDialog));
    Navigator.of(dialogContext).pop('不应保存');
    await settleCommon(tester);
    expect(saved, isEmpty);
    expect(find.text('输入项已移除'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('double confirmation closes only its dialog', (tester) async {
    await openCommon(tester, const Text('保留当前页面'));
    final answer = showMioConfirm('删除设备', '是否删除？', destructive: true);
    await settleCommon(tester);
    await tester.tap(find.text('确定'));
    await tester.tap(find.text('确定'));
    await settleCommon(tester);
    expect(await answer, isTrue);
    expect(find.text('保留当前页面'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking the current option does not repeat its action', (
    tester,
  ) async {
    final changes = <String>[];
    await openCommon(
      tester,
      MioListItem<String>.options(
        title: const Text('连接方式'),
        options: const ['auto', 'manual'],
        value: 'auto',
        textBuilder: (value) => value == 'auto' ? '自动' : '手动',
        onChanged: changes.add,
      ),
    );
    await tester.tap(find.text('连接方式'));
    await settleCommon(tester);
    await tester.tap(find.text('自动').last);
    await settleCommon(tester);
    expect(changes, isEmpty);
    await tester.tap(find.text('手动').last);
    await settleCommon(tester);
    expect(changes, ['manual']);
    expect(tester.takeException(), isNull);
  });
}
