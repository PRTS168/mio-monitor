import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'mio_haptics.dart';

final GlobalKey<NavigatorState> mioRootNavigatorKey = GlobalKey<NavigatorState>();

BuildContext? get _rootCtx => mioRootNavigatorKey.currentContext;

/// Shows a native prism_ui glass banner above the current route.
void showMioBanner(
  String message, {
  BannerLevel level = BannerLevel.info,
  VoidCallback? onTap,
}) {
  if (message.trim().isEmpty) return;
  final ctx = _rootCtx;
  if (ctx == null) return;
  if (level == BannerLevel.warning) {
    MioHaptics.warning();
  } else if (level == BannerLevel.success) {
    MioHaptics.success();
  }
  BannerHost.maybeOf(ctx)?.show(
    message,
    level: level,
    onTap: onTap,
  );
}

BannerLevel bannerLevelFromMessage(String message) {
  final lower = message.toLowerCase();
  if (message.contains('失败') ||
      message.contains('无法') ||
      message.contains('错误') ||
      lower.contains('fail') ||
      lower.contains('error')) {
    return BannerLevel.warning;
  }
  if (message.contains('成功') ||
      message.contains('已导出') ||
      message.contains('已启动') ||
      message.contains('已开启')) {
    return BannerLevel.success;
  }
  return BannerLevel.info;
}

/// Native prism_ui AlertDialog via showFloatingDialog.
Future<void> showMioAlert(
  String title, {
  String? message,
  Widget? child,
  String okText = '知道了',
}) async {
  final ctx = _rootCtx;
  if (ctx == null) return;
  final nav = Navigator.of(ctx, rootNavigator: true);
  await showFloatingDialog<void>(
    context: nav.context,
    child: AlertDialog(
      title: title,
      actions: [
        TextButton(
          onPressed: () {
            MioHaptics.selection();
            nav.pop();
          },
          child: Text(okText),
        ),
      ],
      child: message != null || child != null
          ? Builder(
              builder: (dialogCtx) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (message != null)
                    SelectableText(
                      message,
                      style: AppTextStyle.subheadline.of(dialogCtx).copyWith(
                            color: dialogCtx.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                    ),
                  if (child != null) ...[
                    const SizedBox(height: 12),
                    child,
                  ],
                ],
              ),
            )
          : null,
    ),
  );
}

Future<bool> showMioConfirm(
  String title,
  String message, {
  String confirmText = '确定',
  String cancelText = '取消',
  bool destructive = false,
}) async {
  final ctx = _rootCtx;
  if (ctx == null) return false;
  var result = false;
  final nav = Navigator.of(ctx, rootNavigator: true);
  await showFloatingDialog<void>(
    context: nav.context,
    child: Builder(
      builder: (dialogCtx) {
        return AlertDialog(
          title: title,
          destructive: destructive,
          child: Text(
            message,
            style: AppTextStyle.subheadline.of(dialogCtx).copyWith(
                  color: dialogCtx.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                MioHaptics.selection();
                nav.pop();
              },
              child: Text(cancelText),
            ),
            FilledButton(
              onPressed: () {
                result = true;
                if (destructive) {
                  MioHaptics.warning();
                } else {
                  MioHaptics.confirm();
                }
                nav.pop();
              },
              child: Text(confirmText),
            ),
          ],
        );
      },
    ),
  );
  return result;
}

Future<void> copyMioText(String text, [String tip = '已复制到剪贴板']) async {
  await Clipboard.setData(ClipboardData(text: text));
  showMioBanner(tip, level: BannerLevel.success);
}

/// Push a secondary full-screen page onto the root PrismApp Navigator so it
/// covers the shell's bottom dock and global top bar (branch "整页二级页" style).
Future<T?> mioPushFullPage<T>(Widget page) {
  final ctx = mioRootNavigatorKey.currentContext;
  if (ctx == null) return Future<T?>.value(null);
  return BaseNavigator.push<T>(ctx, page);
}
