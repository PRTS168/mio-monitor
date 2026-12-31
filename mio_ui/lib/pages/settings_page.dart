import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';
import 'about_page.dart';
import 'onboarding_sheet.dart';
import 'remote_device_page.dart';
import 'sensors_page.dart';
import 'theme_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final model = '${store.device['brand'] ?? store.device['manufacturer'] ?? ''} ${store.device['model'] ?? 'Mio 设备'}'.trim();
    final remote = store.remote;
    final scanning = store.remoteScanning;
    final agent = store.agent;
    final agentRunning = asBool(agent['running']);

    return MioPageScaffold(
      title: '设置',
      store: store,
      onRefresh: () => store.refresh(force: true),
      actions: [
        IconButtonData(
          glyph: AppGlyphs.search,
          tooltip: '搜索设置（快速入口）',
          onPressed: null,
          menuItems: () => [
            PopupMenuItem(label: '主题与外观', glyph: AppGlyphs.palette, onPressed: () => _pushWidget(context, ThemePage(store: store))),
            PopupMenuItem(label: '全量传感器', glyph: AppGlyphs.radar, onPressed: () => _pushWidget(context, SensorsPage(store: store))),
            PopupMenuItem(label: '关于与许可证', glyph: AppGlyphs.info, onPressed: () => _pushWidget(context, AboutPage(store: store))),
            PopupMenuItem(label: '重看新手引导', glyph: AppGlyphs.paintbrush, onPressed: () => showMioOnboardingSheet(context, store)),
          ],
        ),
      ],
      children: [
        SectionCard(
          onPressed: () => _pushWidget(context, ThemePage(store: store)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        statusPill(context, store.privTag, scheme.primary),
                        if (store.isDemo) statusPill(context, '演示数据', scheme.tertiary),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(model, style: AppTextStyle.title2.of(context, emphasized: true)),
                    const SizedBox(height: 4),
                    Text(
                      'Android ${store.device['android'] ?? '—'} (SDK ${store.device['sdk'] ?? '—'}) · ${store.device['socName'] ?? store.device['soc'] ?? 'SoC'}',
                      style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Text('主题、动效、权限、保活与远程监控管理', style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              mioArt('mio_settings.png', size: 80, enabled: store.showArtwork),
            ],
          ),
        ),

        // ---------------- 外观 ----------------
        generateSection(
          title: '外观与动效',
          items: [
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.palette),
              title: const Text('主题与外观'),
              subtitle: const Text('液态玻璃、配色风格、底栏样式与切页动画'),
              builder: (_) => ThemePage(store: store),
            ),
            MioListItem.toggle(
              leading: const GlyphIcon(AppGlyphs.motion),
              title: const Text('减少动效'),
              subtitle: const Text('减少页面与弹窗过渡动画'),
              value: store.reduceMotion,
              onChanged: (v) => store.setPref('reduceMotion', v),
            ),
            MioListItem.toggle(
              leading: const GlyphIcon(AppGlyphs.paintbrush),
              title: const Text('显示角色立绘'),
              subtitle: const Text('在各页面展示 Mio 角色插画'),
              value: store.showArtwork,
              onChanged: (v) => store.setPref('showArtwork', v),
            ),
          ],
        ),

        // ---------------- 提权 ----------------
        generateSection(
          title: '权限与提权 (Root / Shizuku)',
          footer: '授予 Root 或 Shizuku 后可读取内核调度、完整 GPU 节点与高精度传感器权限标签。',
          items: [
            MioListItem(
              leading: GlyphIcon(AppGlyphs.key, color: (store.rootAvailable || store.shizukuActive) ? scheme.primary : scheme.onSurfaceVariant),
              title: const Text('当前权限状态'),
              subtitle: Text('Root ${store.rootAvailable ? '可用' : '不可用'} · Shizuku ${store.shizukuActive ? '运行中' : '未连接'}${store.shizukuAuthorized ? ' (已授权)' : ''}'),
              trailing: statusPill(context, store.privTag, scheme.primary),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.bolt),
              title: const Text('一键提权检测'),
              subtitle: const Text('自动检测并激活 Root / Shizuku 高级采集'),
              onTap: () async {
                final msg = await store.oneClickAuth();
                showMioBanner(msg, level: bannerLevelFromMessage(msg));
                await store.refresh(force: true);
              },
              contextMenuEnabled: true,
              contextMenuBuilder: (_) => [
                PopupMenuItem(label: '申请 Shizuku 授权', onPressed: () async => store.requestShizukuPermission()),
                PopupMenuItem(label: '打开 Shizuku 管理器', onPressed: () => store.launchShizuku()),
              ],
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.lockOpen),
              title: const Text('请求 Shizuku 授权'),
              subtitle: const Text('向已运行的 Shizuku 服务请求授权弹窗'),
              onTap: () async {
                await store.requestShizukuPermission();
                showMioBanner('已发送 Shizuku 授权请求', level: BannerLevel.info);
              },
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.appsList),
              title: const Text('启动 Shizuku 应用'),
              trailing: const GlyphIcon(AppGlyphs.chevronForward),
              onTap: () => store.launchShizuku(),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.link),
              title: const Text('Shizuku 官方使用指南'),
              subtitle: const Text('shizuku.rikka.app'),
              trailing: const GlyphIcon(AppGlyphs.chevronForward),
              onTap: () => store.openUrl('https://shizuku.rikka.app/zh-hans/guide/setup/'),
            ),
          ],
        ),

        // ---------------- 局域网监控端 ----------------
        generateSection(
          title: '局域网设备监控（监控其它设备）',
          footer: '确保目标设备已开启「被监控端 Agent」并与本机处于同一局域网，支持自动发现或手动添加 IP。',
          items: [
            MioListItem.toggle(
              leading: const GlyphIcon(AppGlyphs.radar),
              title: const Text('局域网设备扫描'),
              subtitle: Text(scanning ? '正在通过 mDNS / NSD 搜索附近的 Agent…' : '开启以发现局域网内的 Mio Agent'),
              value: scanning,
              onChanged: (v) => v ? store.startMonitorScan() : store.stopMonitorScan(),
            ),
            if (scanning)
              const Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: const LinearProgressIndicator(value: null, minHeight: 3),
              ),
            MioListItem.toggle(
              title: const Text('自动连接已发现设备'),
              subtitle: const Text('发现新 Agent 后自动建立监控连接'),
              value: asBool(remote['autoConnect']),
              onChanged: (v) => store.setMonitorAutoConnect(v),
            ),
            MioListItem.toggle(
              title: const Text('断线自动重连'),
              subtitle: const Text('连接中断后按退避策略自动恢复会话'),
              value: asBool(remote['autoReconnect']),
              onChanged: (v) => store.setMonitorAutoReconnect(v),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.add),
              title: const Text('手动添加 IP 地址'),
              subtitle: const Text('输入目标设备的 IP 与端口（默认 45810）'),
              onTap: () => _addManualDevice(context),
            ),
          ],
        ),

        generateSection(
          title: '远端设备列表 (${store.remoteDevices.length})',
          items: [
            if (store.remoteDevices.isEmpty)
              const MioListItem(
                leading: const GlyphIcon(AppGlyphs.wifiOff),
                title: const Text('暂无已发现的远端设备'),
                subtitle: const Text('开启上方扫描或在另一台设备开启 Agent 服务'),
              ),
            for (final d in store.remoteDevices)
              _buildRemoteDeviceItem(context, d),
          ],
          last: true,
        ),

        // ---------------- 被监控端 Agent ----------------
        generateSection(
          title: '被监控端 Agent 服务',
          footer: '开启后本机将作为数据提供方，允许局域网内其他运行 Mio Monitor 的设备实时读取本机硬件状态。',
          items: [
            SectionCard(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(agentRunning ? 'Agent 正在运行' : 'Agent 已停止', style: AppTextStyle.headline.of(context, emphasized: true)),
                            const SizedBox(height: 4),
                            Text(
                              agentRunning ? '监听端口 ${agent['port'] ?? '—'} · 已连接 ${asList(agent['clients']).length} 台客户端' : '开启后其它设备可连接本机读取遥测数据',
                              style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      statusPill(context, agentRunning ? 'ONLINE' : 'OFFLINE', agentRunning ? scheme.primary : scheme.onSurfaceVariant),
                    ],
                  ),
                  if (agentRunning) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(value: null, minHeight: 2),
                  ],
                  const SizedBox(height: 4),
                ],
              ),
            ),
            MioListItem.toggle(
              leading: const GlyphIcon(AppGlyphs.wifi),
              title: const Text('启用被监控服务'),
              subtitle: Text(agentRunning ? '服务运行中，点击关闭' : '启动局域网遥测广播与 TCP 数据服务'),
              value: agentRunning,
              onChanged: (v) async {
                final msg = v ? await store.startAgent() : await store.stopAgent();
                showMioBanner(msg, level: bannerLevelFromMessage(msg));
              },
            ),
            MioListItem.toggle(
              title: const Text('Agent 运行时保持屏幕常亮'),
              subtitle: const Text('避免息屏后系统冻结网络或采集线程'),
              value: store.agentKeepAwake,
              onChanged: (v) => store.setAgentKeepAwake(v),
            ),
            MioListItem(
              title: const Text('已连接客户端'),
              subtitle: Text(_clientsSummary(agent)),
              trailing: Text('${asList(agent['clients']).length} 台', style: AppTextStyle.footnote.of(context).toTabular),
              onTap: () => _showClientsSheet(context, agent),
            ),
          ],
        ),

        // ---------------- 保活 ----------------
        generateSection(
          title: '后台保活与白名单',
          footer: '国产 ROM 需要在系统设置中允许自启动与后台运行，以保证长时间温度与频率采样不中断。',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.lock),
              title: const Text('电池优化白名单'),
              subtitle: Text(store.batteryWhitelisted ? '已加入系统电池优化忽略名单' : '未加入白名单，后台可能被系统限制'),
              trailing: statusPill(context, store.batteryWhitelisted ? '已允许' : '未允许', store.batteryWhitelisted ? scheme.primary : scheme.tertiary),
              onTap: () async {
                await store.requestBatteryWhitelist();
                showMioBanner('已请求系统电池白名单设置页', level: BannerLevel.info);
              },
            ),
            for (final item in store.keepAlive)
              MioListItem(
                title: Text('${item['title'] ?? item['id'] ?? ''}'),
                subtitle: Text('${item['sub'] ?? ''}'),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Text('${item['button'] ?? '设置'}', textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.footnote.of(context).copyWith(color: scheme.primary)),
                ),
                onTap: () => _handleKeepAlive(item),
              ),
          ],
        ),

        // ---------------- 数据与传感器 ----------------
        generateSection(
          title: '数据与硬件工具',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.export),
              title: const Text('导出硬件报告 CSV'),
              subtitle: const Text('导出当前快照与历史曲线至应用外部目录'),
              onTap: () async {
                final res = await store.exportCsv();
                await showMioAlert('导出结果', message: res, okText: '知道了');
              },
            ),
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.radar),
              title: const Text('全量传感器列表'),
              subtitle: const Text('查看所有物理/虚拟传感器实时数值与规格'),
              builder: (_) => SensorsPage(store: store),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.refresh),
              title: const Text('立即强制刷新快照'),
              subtitle: Text('上次采样：${store.frame['sampleMs'] != null ? '${store.frame['sampleMs']} ms' : '—'} · 数据源：${store.isDemo ? '桌面演示引擎' : '原生采集桥'}'),
              onTap: () => store.refresh(force: true),
            ),
          ],
        ),

        // ---------------- 关于 ----------------
        generateSection(
          title: '引导与关于',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.info),
              title: const Text('新手引导与权限说明'),
              subtitle: const Text('重新查看 Root/Shizuku、电池与 Agent 上手教程'),
              onTap: () => showMioOnboardingSheet(context, store),
            ),
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.sliders),
              title: const Text('关于 Mio Monitor 与开源许可证'),
              subtitle: Text('版本 ${store.device['appVersion'] ?? '2.0.0'} · GPLv3 开源'),
              builder: (_) => AboutPage(store: store),
            ),
          ],
          last: true,
        ),
      ],
    );
  }

  Widget _buildRemoteDeviceItem(BuildContext context, Map<String, dynamic> d) {
    final scheme = context.colorScheme;
    final key = d['key']?.toString() ?? '';
    final name = d['serviceName']?.toString() ?? d['host']?.toString() ?? '未知设备';
    final state = d['state']?.toString() ?? 'OFFLINE';
    final info = asMap(d['info']);
    final stateLabel = switch (state) {
      'ONLINE' => '在线',
      'CONNECTING' => '连接中',
      'RETRYING' => '重连中',
      'DISCOVERED' => '已发现',
      _ => '离线',
    };
    final stateColor = switch (state) {
      'ONLINE' => scheme.primary,
      'CONNECTING' || 'RETRYING' => scheme.tertiary,
      'DISCOVERED' => scheme.secondary,
      _ => scheme.onSurfaceVariant,
    };

    return MioListItem.open(
      leading: GlyphIcon(AppGlyphs.devices, color: stateColor),
      title: Text(name),
      subtitle: Text('${d['host'] ?? ''}:${d['port'] ?? ''} · $stateLabel${info['socName'] != null ? ' · ${info['socName']}' : ''}'),
      builder: (_) => RemoteDevicePage(store: store, deviceKey: key),
    );
  }

  void _addManualDevice(BuildContext context) async {
    final text = await showFloatingDialog<String>(
      context: context,
      child: InputDialog(
        title: '手动添加设备',
        value: '',
        hintText: '例如 192.168.1.20:45810',
        description: '输入目标设备局域网 IP 地址，冒号后可指定端口（默认 45810）',
        keyboardType: TextInputType.url,
        validator: (v) {
          final s = (v ?? '').trim();
          if (s.isEmpty) return '请输入 IP 地址';
          if (s.contains(':')) {
            final parts = s.split(':');
            final p = int.tryParse(parts.last);
            if (parts.first.isEmpty || p == null || p <= 0 || p > 65535) return '端口无效，应为 1–65535';
          }
          return null;
        },
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    final raw = text.trim();
    var host = raw;
    var port = 45810;
    if (raw.contains(':')) {
      final parts = raw.split(':');
      host = parts.first.trim();
      port = int.tryParse(parts.last.trim()) ?? 45810;
    }
    try {
      final key = await store.manualAddDevice(host, port);
      showMioBanner('已添加设备 $key，开始连接…', level: BannerLevel.success);
    } catch (e) {
      showMioBanner('添加设备失败：$e', level: BannerLevel.error);
    }
  }

  void _handleKeepAlive(Map<String, dynamic> item) {
    final id = item['id']?.toString() ?? '';
    if (id == 'recent' || id == 'lock') {
      showMioAlert('最近任务锁定提示', message: store.recentLockTip.isNotEmpty ? store.recentLockTip : '在系统最近任务界面下拉或点击本应用卡片菜单，选择「锁定」防止后台被一键清理。');
      return;
    }
    if (id == 'battery') {
      store.requestBatteryWhitelist();
      return;
    }
    store.launchBrandKeepAlive(id);
  }

  String _clientsSummary(Map<String, dynamic> agent) {
    final list = asList(agent['clients']);
    if (list.isEmpty) return '暂无客户端连接到本机 Agent';
    return list.map<String>((e) => '${asMap(e)['host'] ?? ''}').where((s) => s.isNotEmpty).take(3).join('、');
  }

  void _showClientsSheet(BuildContext context, Map<String, dynamic> agent) {
    showSnapSheet<void>(
      context,
      builder: (context, controller) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final clients = asList(store.agent['clients']);
          return MioPageScaffold(
            title: '已连接客户端',
            store: store,
            children: [
              generateSection(
                title: '当前会话 (${clients.length})',
                items: [
                  if (clients.isEmpty)
                    const MioListItem(
                      title: const Text('暂无客户端连接'),
                      subtitle: const Text('其它设备通过局域网监控连接本机后会显示在此处'),
                    ),
                  for (final c in clients)
                    MioListItem(
                      title: Text('${asMap(c)['host'] ?? '未知客户端'}'),
                      subtitle: Text('连接时间：${asMap(c)['connectedAt'] ?? '—'}'),
                    ),
                ],
                last: true,
              ),
            ],
          );
        },
      ),
    );
  }

  void _pushWidget(BuildContext context, Widget page) {
    BaseNavigator.push(context, page);
  }
}
