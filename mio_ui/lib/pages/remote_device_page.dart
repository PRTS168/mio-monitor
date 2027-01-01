import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

/// Detail page for a discovered or manually-added LAN monitored device.
class RemoteDevicePage extends StatelessWidget {
  const RemoteDevicePage({
    super.key,
    required this.store,
    required this.deviceKey,
  });

  final MioStore store;
  final String deviceKey;

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final scheme = context.colorScheme;
    Map<String, dynamic>? dev;
    for (final d in store.remoteDevices) {
      if (d['key']?.toString() == deviceKey) {
        dev = d;
        break;
      }
    }
    final info = asMap(dev?['info']);
    final name =
        (dev?['name'] ??
                info['name'] ??
                dev?['serviceName'] ??
                dev?['host'] ??
                '未知设备')
            .toString();
    final state = dev?['state']?.toString() ?? 'OFFLINE';
    final snap = asMap(dev?['snap']);
    final hasSnap = snap.isNotEmpty;

    final cpuTotal = asDouble(snap['cpuTotal']);
    final gpuBusy = asDouble(snap['gpuBusy']);
    final mem = asMap(snap['mem']);
    final batt = asMap(snap['battery']);
    final temps = asList(snap['hal']).map(asMap).toList(growable: false);
    final cooling = asList(snap['cooling']).map(asMap).toList(growable: false);

    return MioPageScaffold(
      title: '设备详情',
      store: store,
      onRefresh: () async {
        await store.connectDevice(deviceKey);
        await store.refresh(force: true);
      },
      actions: [
        IconButtonData(
          glyph: AppGlyphs.more,
          tooltip: '设备操作',
          onPressed: null,
          menuItems: () => [
            PopupMenuItem(
              label: '立即重连',
              glyph: AppGlyphs.refresh,
              onPressed: () async {
                await store.connectDevice(deviceKey);
                showMioBanner('已发起重连请求', level: BannerLevel.info);
              },
            ),
            PopupMenuItem(
              label: '复制连接地址',
              glyph: AppGlyphs.copy,
              onPressed: () =>
                  copyMioText('${dev?['host'] ?? ''}:${dev?['port'] ?? ''}'),
            ),
            PopupMenuItem(
              label: '删除此设备',
              glyph: AppGlyphs.delete,
              danger: true,
              onPressed: () async {
                final ok = await showMioConfirm(
                  '删除远端设备',
                  '确定将 $name 从监控列表移除吗？',
                  destructive: true,
                  confirmText: '删除',
                );
                if (!ok) return;
                await store.removeDevice(deviceKey);
                if (context.mounted) Navigator.of(context).maybePop();
                showMioBanner('已移除设备 $name', level: BannerLevel.info);
              },
            ),
          ],
        ),
      ],
      children: [
        SectionCard(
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
                        if (state == 'ERROR')
                          statusPill(
                            context,
                            '连接失败',
                            connStateColor(context, state),
                          )
                        else
                          Text(
                            _stateLabel(state),
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(color: scheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      name,
                      style: AppTextStyle.title2.of(context, emphasized: true),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${dev?['host'] ?? '—'}:${dev?['port'] ?? '—'} · 延迟 ${dev?['latencyMs'] ?? '—'} ms · 来源 ${dev?['source'] ?? '—'}',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (dev?['log'] != null && '${dev?['log']}'.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${dev?['log']}',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () async {
                            await store.connectDevice(deviceKey);
                            showMioBanner(
                              '正在尝试连接 $name…',
                              level: BannerLevel.info,
                            );
                          },
                          child: const Text('连接 / 重连'),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            final ok = await showMioConfirm(
                              '删除设备',
                              '确定移除 $name？',
                              destructive: true,
                              confirmText: '移除',
                            );
                            if (!ok) return;
                            await store.removeDevice(deviceKey);
                            if (context.mounted)
                              Navigator.of(context).maybePop();
                          },
                          child: const Text('移除'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              mioArt('mio_cpu.png', size: 78, enabled: store.showArtwork),
            ],
          ),
        ),

        if (!hasSnap) ...[
          const SizedBox(height: 12),
          SectionCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                children: [
                  Text(
                    state == 'ONLINE' ? '等待首帧硬件数据返回…' : '设备当前未在线，暂无硬件快照',
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: state == 'ONLINE' ? null : 0),
                ],
              ),
            ),
          ),
        ],

        if (hasSnap) ...[
          const SizedBox(height: 12),
          HeroMetricCard(
            title: '远端 CPU 负载',
            value: fmtNum(cpuTotal, 1),
            unit: '%',
            glyph: AppGlyphs.cpu,
            accent: scheme.onSurface,
            caption:
                '调度 ${snap['governor'] ?? '—'} · GPU ${fmtNum(gpuBusy, 0)}% (${fmtNum(asDouble(snap['gpuFreq']), 0)} MHz)',
          ),
          const SizedBox(height: 10),
          miniRow(
            MiniStatCard(
              label: '远端 GPU',
              value: fmtNum(gpuBusy, 0),
              unit: '%',
              accent: scheme.onSurface,
              caption: '${fmtNum(asDouble(snap['gpuTemp']), 1)}°C',
            ),
            MiniStatCard(
              label: '远端内存',
              value: fmtNum(asDouble(mem['usedPercent']), 1),
              unit: '%',
              accent: scheme.onSurface,
              caption: '可用 ${fmtNum(asDouble(mem['availGB']), 2)} GB',
            ),
          ),
          const SizedBox(height: 10),
          miniRow(
            MiniStatCard(
              label: '远端电池',
              value: fmtNum(asDouble(batt['capacity']), 0),
              unit: '%',
              accent: batteryColorOf(context, asDouble(batt['capacity'])),
              caption:
                  '${fmtNum(asDouble(batt['powerW']), 1)} W · ${fmtNum(asDouble(batt['tempC']), 1)}°C',
            ),
            MiniStatCard(
              label: '热状态码',
              value: '${snap['thermalStatus'] ?? '0'}',
              accent: scheme.onSurface,
              caption: 'SoC ${info['socName'] ?? info['soc'] ?? '—'}',
            ),
          ),
          mioAnimatedSection(
            title: '设备信息',
            items: [
              MioListItem(
                title: const Text('型号 / 品牌'),
                trailing: Text(
                  '${info['brand'] ?? ''} ${info['model'] ?? ''}'.trim(),
                ),
              ),
              MioListItem(
                title: const Text('Android 版本'),
                trailing: Text(
                  'Android ${info['android'] ?? '—'} (SDK ${info['sdk'] ?? '—'})',
                ),
              ),
              MioListItem(
                title: const Text('SoC'),
                trailing: Text('${info['socName'] ?? info['soc'] ?? '—'}'),
              ),
              MioListItem(
                title: const Text('内核版本'),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 190),
                  child: Text(
                    '${info['kernel'] ?? '—'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ),
              MioListItem(
                title: const Text('提权级别'),
                trailing: Text('${info['privLabel'] ?? info['priv'] ?? '—'}'),
              ),
            ],
          ),
          if (cooling.isNotEmpty)
            mioAnimatedSection(
              title: '远端热缓解设备',
              items: [
                for (final (i, c) in cooling.indexed)
                  MioListItem(
                    key: ValueKey('remote_cool_${c['name']}_$i'),
                    title: Text('${c['name']}'),
                    trailing: Text(
                      '${c['cur']} / ${c['max']} (${asBool(c['active']) ? '工作' : '停止'})',
                    ),
                  ),
              ],
            ),
          if (temps.isNotEmpty)
            mioAnimatedSection(
              title: '远端 HAL 温度 (${temps.length})',
              items: [
                for (final (i, h) in temps.indexed)
                  MioListItem(
                    key: ValueKey('remote_hal_${h['name']}_${h['type']}_$i'),
                    title: Text('${h['name']}'),
                    subtitle: Text('${h['type'] ?? ''}'),
                    trailing: Text(
                      '${fmtNum(asDouble(h['tempC']), 1)}°C',
                      style: AppTextStyle.body
                          .of(context)
                          .toTabular
                          .copyWith(
                            color: tempColorOf(context, asDouble(h['tempC'])),
                          ),
                    ),
                  ),
              ],
              last: true,
            ),
        ],
      ],
    );
  }
}

String _stateLabel(String state) {
  switch (state) {
    case 'ONLINE':
    case 'CONNECTED':
      return '在线';
    case 'CONNECTING':
      return '连接中';
    case 'RETRYING':
      return '重连中';
    case 'DISCOVERED':
      return '已发现';
    default:
      return '离线';
  }
}

Color connStateColor(BuildContext context, String state) {
  switch (state) {
    case 'ERROR':
      return const Color(0xFFE5484D);
    default:
      return context.colorScheme.onSurfaceVariant;
  }
}
