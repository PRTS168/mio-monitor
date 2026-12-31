import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key, required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final d = store.device;
    final ver = d['appVersion']?.toString() ?? '2.0.0';

    final infoRows = <(String, String)>[
      ('制造商', '${d['manufacturer'] ?? '—'}'),
      ('品牌', '${d['brand'] ?? '—'}'),
      ('型号', '${d['model'] ?? '—'}'),
      ('设备代号', '${d['device'] ?? '—'}'),
      ('产品名称', '${d['product'] ?? '—'}'),
      ('SoC / 平台', '${d['socName'] ?? d['soc'] ?? '—'} (${d['platform'] ?? '—'})'),
      ('CPU 架构', '${d['abi'] ?? '—'}'),
      ('Android 版本', 'Android ${d['android'] ?? '—'} (SDK ${d['sdk'] ?? '—'})'),
      ('安全补丁日期', '${d['securityPatch'] ?? '—'}'),
      ('内核版本', '${d['kernel'] ?? '—'}'),
      ('屏幕参数', '${d['screen'] ?? '—'} @ ${d['refreshRate'] ?? '—'}Hz'),
      ('内存 / 存储', '${d['mem'] ?? '—'} / ${d['storage'] ?? '—'}'),
    ];

    return MioPageScaffold(
      title: '关于 Mio Monitor',
      store: store,
      children: [
        SectionCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mio Monitor', style: AppTextStyle.title1.of(context, emphasized: true)),
                    const SizedBox(height: 6),
                    Text('版本 $ver · 分支 refactor/flclash-ui', style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 10),
                    Text('新一代硬件遥测监控与跨设备集群观测工具。底层采用原生 Kotlin 高频采样与 Shizuku/Root 权限增强，界面层完整内嵌 FlClash 官方 Prism UI 设计体系。', style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
                  ],
                ),
              ),
              mioArt('mio_dashboard.png', size: 92, enabled: store.showArtwork),
            ],
          ),
        ),

        generateSection(
          title: '开源与致谢',
          footer: '本应用整体以 GNU General Public License v3.0 开源发布。原 Mio Monitor 的 MIT 授权部分保留原始版权声明；prism_ui 与 FlClash 部分遵循 GPL-3.0 授权。',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.link),
              title: const Text('项目 GitHub 仓库'),
              subtitle: const Text('github.com/PRTS168/mio-monitor'),
              trailing: const GlyphIcon(AppGlyphs.chevronForward),
              onTap: () => store.openUrl('https://github.com/PRTS168/mio-monitor'),
              contextMenuEnabled: true,
              contextMenuBuilder: (_) => [
                PopupMenuItem(label: '复制仓库地址', onPressed: () => copyMioText('https://github.com/PRTS168/mio-monitor')),
              ],
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.liquidGlass),
              title: const Text('Prism UI (FlClash 官方 UI 库)'),
              subtitle: const Text('prism_ui@2c76840 · 完整原版组件与液态玻璃'),
              trailing: const GlyphIcon(AppGlyphs.chevronForward),
              onTap: () => store.openUrl('https://github.com/chen08209/prism_ui'),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.paintbrush),
              title: const Text('FlClash 项目参考'),
              subtitle: const Text('界面壳层、切页机制与主题预览 1:1 参考'),
              trailing: const GlyphIcon(AppGlyphs.chevronForward),
              onTap: () => store.openUrl('https://github.com/chen08209/FlClash'),
            ),
          ],
        ),

        generateSection(
          title: '许可证与法律声明全文',
          items: [
            MioListItem(
              title: const Text('GPL-3.0 许可证全文'),
              subtitle: const Text('GNU General Public License v3.0'),
              onTap: () => _openLicenseDoc(context, 'GNU General Public License v3.0', 'assets/licenses/GPL-3.0.txt'),
            ),
            MioListItem(
              title: const Text('NOTICE 版权声明'),
              subtitle: const Text('原始 MIT 声明、衍生作品与修改说明'),
              onTap: () => _openLicenseDoc(context, '版权声明 NOTICE', 'assets/licenses/NOTICE.txt'),
            ),
            MioListItem(
              title: const Text('第三方组件声明'),
              subtitle: const Text('prism_ui / Flutter / HCT / Shapes / Shizuku 等'),
              onTap: () => _openLicenseDoc(context, '第三方开源组件声明', 'assets/licenses/THIRD_PARTY_NOTICES.md'),
            ),
          ],
        ),

        generateSection(
          title: '本机硬件与系统参数',
          items: [
            for (final (label, value) in infoRows)
              MioListItem(
                title: Text(label),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 210),
                  child: Text(value, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant)),
                ),
                onTap: () => copyMioText('$label: $value', '已复制 $label'),
              ),
          ],
          last: true,
        ),
      ],
    );
  }

  void _openLicenseDoc(BuildContext context, String title, String assetPath) {
    showSnapSheet<void>(
      context,
      builder: (context, controller) {
        return _LicenseDocView(title: title, assetPath: assetPath, store: store);
      },
    );
  }
}

class _LicenseDocView extends StatelessWidget {
  const _LicenseDocView({required this.title, required this.assetPath, required this.store});

  final String title;
  final String assetPath;
  final MioStore store;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _loadLicenseString(assetPath),
      builder: (context, snap) {
        return MioPageScaffold(
          title: title,
          store: store,
          children: [
            SectionCard(
              child: snap.hasError
                  ? Text('未能加载许可证文件 $assetPath：${snap.error}', style: AppTextStyle.footnote.of(context))
                  : !snap.hasData
                      ? const Padding(padding: EdgeInsets.all(24), child: Center(child: LinearProgressIndicator(value: null)))
                      : SelectableText(snap.data!, style: AppTextStyle.caption1.of(context).copyWith(height: 1.5)),
            ),
          ],
        );
      },
    );
  }
}

Future<String> _loadLicenseString(String assetPath) async {
  try {
    return await rootBundle.loadString(assetPath);
  } catch (_) {
    return rootBundle.loadString('packages/mio_ui/$assetPath');
  }
}