import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph.dart';

import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';
import '../ui/mio_haptics.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

/// Opens the onboarding / privilege & keep-alive guide as a native snap sheet.
Future<void> showMioOnboardingSheet(
  BuildContext context,
  MioStore store, {
  bool feedback = true,
}) async {
  if (feedback) MioHaptics.selection();
  final closed = showSnapSheet<void>(
    context,
    builder: (sheetContext, scrollController) {
      return MioOnboardingSheet(store: store);
    },
  );
  // Opening the guide consumes its automatic first-run presentation, even if
  // it is later dismissed with Back or a swipe instead of the final button.
  if (!store.onboardDone) {
    await store.setPref('onboardDone', true);
  }
  await closed;
}

class MioOnboardingSheet extends StatelessWidget {
  const MioOnboardingSheet({super.key, required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final scheme = context.colorScheme;
    final rootOk = store.rootAvailable;
    final shizukuOk = store.shizukuAuthorized;
    final batteryOk = store.batteryWhitelisted;

    Widget stepCard({
      required String title,
      required String desc,
      required bool done,
      required Glyph icon,
      required VoidCallback action,
      required String actionLabel,
    }) {
      return SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: ShapeDecoration(
                    color: scheme.onSurface.opacity10,
                    shape: AppShape.all(AppCorner.md),
                  ),
                  alignment: Alignment.center,
                  child: GlyphIcon(
                    done ? AppGlyphs.check : icon,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyle.body
                            .of(context, emphasized: true)
                            .copyWith(color: scheme.onSurface),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              desc,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant, height: 1.45),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(onPressed: action, child: Text(actionLabel)),
              ],
            ),
          ],
        ),
      );
    }

    return MioPageScaffold(
      title: '使用引导',
      store: store,
      showLeading: true,
      onRefresh: null,
      children: [
        SectionCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '权限与后台运行',
                      style: AppTextStyle.title3
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '无需授权可查看电池与内存。更多硬件数据需要 Root 或 Shizuku；后台运行和局域网监控可按需开启。',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                    ),
                  ],
                ),
              ),
              mioArt(
                'mio_expr_hi_head.png',
                size: 76,
                enabled: store.showArtwork,
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        stepCard(
          title: '授予 ROOT 或 Shizuku 权限',
          desc: rootOk
              ? '已获取 ROOT 权限，可读全量热区、GPU 节点与底层功耗。'
              : shizukuOk
              ? 'Shizuku 已授权，可读取增强传感器与系统热区数据。'
              : 'ROOT 设备自动提权；非 ROOT 设备可启动 Shizuku 后一键请求授权。',
          done: rootOk || shizukuOk,
          icon: AppGlyphs.key,
          actionLabel: rootOk || shizukuOk ? '已授权' : '授予权限',
          action: () async {
            if (rootOk || shizukuOk) return;
            final msg = await store.oneClickAuth();
            showMioBanner(msg, level: bannerLevelFromMessage(msg));
          },
        ),
        const SizedBox(height: 12),
        stepCard(
          title: '关闭电池优化 / 加入白名单',
          desc: '避免息屏后系统冻结 Mio 采样与局域网被监控服务（Agent）。',
          done: batteryOk,
          icon: MioGlyphs.batteryBolt,
          actionLabel: batteryOk ? '已加入白名单' : '去设置白名单',
          action: () async {
            await store.requestBatteryWhitelist();
            showMioBanner(
              store.batteryWhitelisted ? '已加入电池优化白名单' : '请在系统弹窗中选择“允许”',
              level: store.batteryWhitelisted
                  ? BannerLevel.success
                  : BannerLevel.info,
            );
          },
        ),
        const SizedBox(height: 12),
        stepCard(
          title: '局域网监控',
          desc: '在设置中可监控同一局域网的其他设备，也可开启被监控服务供其他设备读取。请仅在可信局域网使用。',
          done: false,
          icon: AppGlyphs.radar,
          actionLabel: '开始使用',
          action: () {
            Navigator.of(context).maybePop();
          },
        ),
      ],
    );
  }
}
