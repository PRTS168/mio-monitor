import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph_icon.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

/// 被监控模式（分支 AgentScreen 整页布局）：
/// 服务状态 / 身份与权限 / 守护与保活 / 已连接监控端
class AgentPage extends StatefulWidget {
  const AgentPage({super.key, required this.store});

  final MioStore store;

  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _AgentPageState extends State<AgentPage> {
  bool _busy = false;

  Future<void> _toggleService(bool running) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final msg = running
          ? await widget.store.stopAgent()
          : await widget.store.startAgent();
      showMioBanner(msg);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: widget.store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final agent = store.agent;
    final clients = asList(agent['clients']);
    final running =
        agent['running'] == true ||
        agent['running'] == 'true' ||
        agent['state'] == 'RUNNING';
    final port = asInt(agent['port']) ?? 45810;

    return MioPageScaffold(
      title: '被监控模式',
      store: store,
      children: [
        SectionCard(
          title: '服务状态',
          subtitle: '开启后网络可达的设备可无需配对读取设备名称与遥测，数据未加密，请仅在可信局域网使用',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      running ? '被监控服务运行中' : '被监控服务未运行',
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '监听端口 $port · 已连接 ${clients.length} 台监控端',
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : () => _toggleService(running),
                child: Text(running ? '停止被监控服务' : '启动被监控服务'),
              ),
            ],
          ),
        ),

        mioAnimatedSection(
          title: '身份与权限',
          items: [
            MioListItem(
              title: const Text('当前提权'),
              trailing: Text(
                store.rootAvailable
                    ? 'Root'
                    : (store.shizukuAuthorized ? 'Shizuku' : '免提权'),
                style: context.listValueStyle,
              ),
            ),
            MioListItem(
              title: const Text('设备型号'),
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 210),
                child: Text(
                  '${store.device['model'] ?? '—'}',
                  style: context.listValueStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            MioListItem(
              title: const Text('角色'),
              trailing: Text('只读数据提供端', style: context.listValueStyle),
            ),
          ],
        ),

        mioAnimatedSection(
          title: '守护与保活',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.lock),
              title: const Text('通知权限'),
              trailing: mioChoiceTrailing(
                context,
                store.notificationGranted ? '已允许' : '去开启',
              ),
              onTap: store.notificationGranted
                  ? null
                  : () async {
                      await store.refreshAgentPrefs();
                      if (!store.notificationGranted) {
                        showMioBanner(
                          '请在系统设置中为 Mio 开启通知权限',
                          level: BannerLevel.warning,
                        );
                      }
                    },
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.bolt),
              title: const Text('忽略电池优化'),
              trailing: mioChoiceTrailing(
                context,
                store.batteryWhitelisted ? '已加入' : '未加入',
              ),
              onTap: () async {
                await store.requestBatteryWhitelist();
              },
            ),
            MioListItem.toggle(
              title: const Text('锁屏保持连接'),
              subtitle: const Text('开启后锁屏继续向监控端推送硬件快照'),
              value: store.agentKeepAwake,
              onChanged: (v) => store.setAgentKeepAwake(v),
            ),
          ],
        ),

        mioAnimatedSection(
          title: '已连接监控端 (${clients.length})',
          last: true,
          items: [
            if (clients.isEmpty)
              const MioListItem(
                key: ValueKey('agent_clients_empty'),
                title: Text('暂无已连接的监控端'),
                subtitle: Text('在另一台设备上打开“监控其他设备”即可发现并连接本机'),
              ),
            for (final (i, c) in clients.indexed)
              Builder(
                key: ValueKey(
                  'agent_client_${asMap(c)['host'] ?? asMap(c)['ip'] ?? i}',
                ),
                builder: (context) {
                  final cm = asMap(c);
                  final host =
                      cm['host']?.toString() ??
                      cm['ip']?.toString() ??
                      c.toString();
                  final name =
                      cm['name']?.toString() ?? cm['model']?.toString() ?? '';
                  return MioListItem(
                    leading: const GlyphIcon(AppGlyphs.wifi),
                    title: Text(name.isNotEmpty ? '$name ($host)' : host),
                    subtitle: cm['since'] != null
                        ? Text('连接自 ${cm['since']}')
                        : null,
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}
