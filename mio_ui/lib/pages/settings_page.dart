import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph_icon.dart';

import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';
import 'agent_page.dart';
import 'license_page.dart';
import 'monitor_page.dart';
import 'onboarding_sheet.dart';
import 'sensors_page.dart';
import 'theme_page.dart';

/// 设置（独立整页，不在底部 Dock；按分支 SettingsScreen 分区组织）：
/// 外观 / 提权通道 / 局域网双模式 / 采样 / 数据 / 设备信息 / 关于
/// 明确排除分支的 OriginOS / iQOO “实验功能”调校页与入口。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});

  final MioStore store;

  Widget _infoItem(BuildContext context, String label, String value) {
    return MioListItem(
      title: Text(label),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Text(
          value,
          textAlign: TextAlign.right,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.listValueStyle,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final device = store.device;
    final rootOk = store.rootAvailable;
    final shAuth = store.shizukuAuthorized || store.shizukuActive;
    final shUp = store.shizukuServiceUp;

    return MioPageScaffold(
      title: '设置',
      store: store,
      bottom: 32,
      children: [
        // 1. 外观
        generateSection(
          title: '外观',
          items: [
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.palette),
              title: const Text('主题与外观'),
              subtitle: const Text('明暗模式 · 种子配色 · 液态玻璃质感 · 切页与返回动效'),
              trailing: mioChoiceTrailing(context, ''),
              builder: (context) => ThemePage(store: store),
            ),
            MioListItem.toggle(
              title: const Text('减少动效'),
              subtitle: const Text('弱化切页、展开与液态玻璃过渡动画'),
              value: store.reduceMotion,
              onChanged: (v) => store.setPref('reduceMotion', v),
            ),
            MioListItem.toggle(
              title: const Text('OLED 纯黑背景'),
              subtitle: const Text('深色模式下使用纯黑底色降低功耗'),
              value: store.pureBlack,
              onChanged: (v) => store.setPref('pureBlack', v),
            ),
          ],
        ),

        // 角色立绘：与参考分支一致的四档背景立绘设置
        SectionCard(
          title: '角色立绘',
          subtitle: '固定于主页面右下角作为背景，半透明玻璃卡片可透出立绘细节',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedControl<String>(
                segments: const [('off', '关闭'), ('small', '小'), ('medium', '中'), ('large', '大')],
                value: store.artworkSize,
                onChanged: (v) => store.setPref('artworkSize', v),
              ),
              const SizedBox(height: 8),
              Text(
                store.artworkSize == 'off'
                    ? '当前已关闭背景立绘'
                    : '当前档位高度 ${store.artworkHeightDp.toInt()} dp · 切换主 Tab 自动切换对应立绘',
                style: AppTextStyle.caption1.of(context).copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),

        // 2. 提权通道
        generateSection(
          title: '提权通道',
          footer: '纯只读采集：授权仅用于读取受内核 SELinux 保护的硬件节点，绝不写入或修改系统调度参数。',
          items: [
            _infoItem(
              context,
              'Root 权限',
              rootOk ? '已授权' : '未获取',
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.key),
              title: const Text('Shizuku'),
              subtitle: Text(shAuth ? '已授权 · 高级只读通道可用' : (shUp ? '服务运行中 · 点击申请授权' : '服务未运行 · 可在 Root 设备启动')),
              trailing: mioChoiceTrailing(context, shAuth ? '已解锁' : '授权'),
              onTap: () async {
                if (shAuth) return;
                await store.requestShizukuPermission();
                await store.refresh(force: true);
              },
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.bolt),
              title: const Text('一键提权检测'),
              subtitle: const Text('自动检测 Root 或 Shizuku 并发起授权'),
              trailing: mioChoiceTrailing(context, '检测'),
              onTap: () async {
                final msg = await store.oneClickAuth();
                showMioBanner(msg, level: bannerLevelFromMessage(msg));
                await store.refresh(force: true);
              },
            ),
            if (shUp || shAuth)
              MioListItem(
                leading: const GlyphIcon(AppGlyphs.link),
                title: const Text('打开 Shizuku 应用'),
                trailing: mioChoiceTrailing(context, ''),
                onTap: () => store.launchShizuku(),
              ),
          ],
        ),

        // 3. 局域网双模式
        generateSection(
          title: '局域网双模式',
          items: [
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.radar),
              title: const Text('被监控模式'),
              subtitle: const Text('将本机作为数据端，允许局域网内其他设备读取'),
              trailing: mioChoiceTrailing(context, store.agent['running'] == true ? '运行中' : '进入'),
              builder: (context) => AgentPage(store: store),
            ),
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.devices),
              title: const Text('监控其他设备'),
              subtitle: Text('mDNS 自动发现同网段被监控设备 · 当前 ${store.remoteDevices.length} 台'),
              trailing: mioChoiceTrailing(context, '进入'),
              builder: (context) => MonitorPage(store: store),
            ),
          ],
        ),

        // 4. 采样与保活
        generateSection(
          title: '采样',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.speed),
              title: const Text('采样周期'),
              subtitle: const Text('前台实时刷新，退到后台自动降频省电'),
              trailing: Text('1s / 3s', style: context.listValueStyle),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.bolt),
              title: const Text('忽略电池优化'),
              subtitle: Text(store.batteryWhitelisted ? '已加入系统白名单' : '未加入白名单，点击申请'),
              trailing: mioChoiceTrailing(context, store.batteryWhitelisted ? '已允许' : '去设置'),
              onTap: () async {
                await store.requestBatteryWhitelist();
                await store.refresh(force: true);
              },
            ),
          ],
        ),

        // 5. 数据
        generateSection(
          title: '数据',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.export),
              title: const Text('导出快照 CSV'),
              subtitle: const Text('导出近期历史采样记录到本地文件'),
              trailing: mioChoiceTrailing(context, '导出'),
              onTap: () async {
                try {
                  final path = await store.exportCsv();
                  showMioBanner('已导出：$path', level: BannerLevel.success);
                } catch (e) {
                  showMioBanner('导出失败：$e', level: BannerLevel.warning);
                }
              },
            ),
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.dataUsage),
              title: const Text('传感器总览'),
              subtitle: const Text('实时通道采样与全部物理传感器列表'),
              trailing: mioChoiceTrailing(context, ''),
              builder: (context) => SensorsPage(store: store),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.info),
              title: const Text('使用引导'),
              subtitle: const Text('重新查看功能与权限说明'),
              trailing: mioChoiceTrailing(context, '重看'),
              onTap: () => showMioOnboardingSheet(context, store),
            ),
          ],
        ),

        // 6. 设备信息（内嵌在设置页）
        generateSection(
          title: '设备信息',
          items: [
            _infoItem(context, '品牌', '${device['manufacturer'] ?? device['brand'] ?? '—'}'),
            _infoItem(context, '机型', '${device['model'] ?? '—'}'),
            _infoItem(context, 'SoC', '${device['socName'] ?? device['soc'] ?? '—'}'),
            _infoItem(context, '平台', '${device['platform'] ?? '—'}'),
            _infoItem(context, '主板代号', '${device['device'] ?? '—'}'),
            _infoItem(context, '系统', 'Android · SDK ${device['sdk'] ?? '—'}'),
            _infoItem(context, '安全补丁', '${device['securityPatch'] ?? '—'}'),
            _infoItem(context, '内核', '${device['kernel'] ?? '—'}'),
            _infoItem(context, '内存', '${device['mem'] ?? '—'}'),
            _infoItem(context, '存储', '${device['storage'] ?? '—'}'),
            _infoItem(context, '屏幕', '${device['screen'] ?? '—'} · ${device['refreshRate'] ?? '—'}Hz'),
          ],
        ),

        // 7. 关于（不含 iQOO / OriginOS 实验功能）
        generateSection(
          title: '关于',
          last: true,
          items: [
            MioListItem(
              title: const Text('Mio 澪 · 硬件监控'),
              trailing: Text('v${device['appVersion'] ?? '2.0.0'}', style: context.listValueStyle),
            ),
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.certificate),
              title: const Text('开源许可'),
              subtitle: const Text('GPL-3.0 与 FlClash / prism_ui 上游声明'),
              trailing: mioChoiceTrailing(context, '查看'),
              builder: (context) => LicensePage(store: store),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.link),
              title: const Text('项目仓库'),
              trailing: mioChoiceTrailing(context, 'GitHub'),
              onTap: () => store.openUrl('https://github.com/PRTS168/mio-monitor'),
            ),
          ],
        ),
      ],
    );
  }
}
