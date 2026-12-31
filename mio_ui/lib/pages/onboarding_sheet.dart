import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph.dart';

import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

/// Opens the onboarding / privilege & keep-alive guide as a native snap sheet.
Future<void> showMioOnboardingSheet(BuildContext context, MioStore store) {
  HapticFeedback.selectionClick();
  return showSnapSheet<void>(
    context,
    builder: (sheetContext, scrollController) {
      return MioOnboardingSheet(store: store);
    },
  );
}

class MioOnboardingSheet extends StatelessWidget {
  const MioOnboardingSheet({super.key, required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) {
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
                    color: done ? scheme.primary.opacity15 : scheme.secondaryContainer,
                    shape: AppShape.all(AppCorner.md),
                  ),
                  alignment: Alignment.center,
                  child: GlyphIcon(
                    done ? AppGlyphs.check : icon,
                    size: 20,
                    color: done ? scheme.primary : scheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyle.body.of(context, emphasized: true)
                            .copyWith(color: scheme.onSurface),
                      ),
                      const SizedBox(height: 2),
                      statusPill(
                        context,
                        done ? '已就绪' : '待开启',
                        done ? scheme.primary : scheme.tertiary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              desc,
              style: AppTextStyle.footnote.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: action,
                  child: Text(actionLabel),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return MioPageScaffold(
      title: 'Mio 监控上手指引',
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
                      '让每一项硬件数据都读得出来',
                      style: AppTextStyle.title3
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '原版 prism_ui 界面与全部原生动效已就绪。完成下面三步，解锁 Root / Shizuku 深度传感与后台常驻监控。',
                      style: AppTextStyle.footnote.of(context).copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                    ),
                  ],
                ),
              ),
              mioArt('mio_expr_hi_head.png', size: 76, enabled: store.showArtwork),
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
          actionLabel: '一键授权',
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
              level: store.batteryWhitelisted ? BannerLevel.success : BannerLevel.info,
            );
          },
        ),
        const SizedBox(height: 12),
        stepCard(
          title: '开启局域网监控 / 被监控服务',
          desc: '同一 Wi-Fi 下自动发现运行 Mio 的设备并实时汇聚；也可开启本机 Agent 让其它设备监控本机。',
          done: true,
          icon: AppGlyphs.radar,
          actionLabel: '开始使用',
          action: () async {
            await store.setPref('onboardDone', true);
            if (context.mounted) {
              Navigator.of(context).maybePop();
            }
            showMioBanner('欢迎使用 Mio Monitor！', level: BannerLevel.success);
          },
        ),
      ],
    );
  }
}
