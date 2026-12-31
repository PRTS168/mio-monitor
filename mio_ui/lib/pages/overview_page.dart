import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph_icon.dart';

import '../bridge/mio_bridge.dart';
import '../shell/mio_shell.dart';
import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';
import 'onboarding_sheet.dart';
import 'sensors_page.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({
    super.key,
    required this.store,
    required this.onSwitchTab,
  });

  final MioStore store;
  final MioSwitchTab onSwitchTab;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final frame = store.frame;
    final cpu = asDouble(frame['cpuTotalPercent']);
    final gpu = store.gpu;
    final mem = store.mem;
    final battery = store.battery;
    final maxT = store.maxThermalC;
    final avgT = asDouble(frame['thermalAvg']);
    final maxFreqMhz = _maxFreq(store);
    final gpuBusy = asDouble(gpu?['busyPercent']);
    final gpuMhz = asDouble(gpu?['freqMHz']);
    final gpuTemp = asDouble(gpu?['temp0C']);
    final memUsed = asDouble(mem?['usedPercent']);
    final soc = asDouble(battery['capacity']);
    final power = asDouble(battery['powerShown']) ?? asDouble(battery['powerW']);
    final charging = asBool(battery['isCharging']) || (power != null && power > 0.3);

    PopupMenuItem copyButton(String label, String text) => PopupMenuItem(
          label: label,
          onPressed: () => copyMioText(text),
        );

    final heroBanner = SectionCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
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
                    statusPill(context, store.privTag, _privColor(context)),
                    statusPill(context, '${store.cores.length} 核在线', scheme.primary),
                    if (store.isDemo) statusPill(context, '演示数据源', scheme.tertiary),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${store.device['brand'] ?? ''} ${store.device['model'] ?? store.device['name'] ?? 'Android'}'.trim(),
                  style: AppTextStyle.title2.of(context, emphasized: true).copyWith(
                        color: scheme.onSurface,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  '热状态 ${_thermalLabel(frame['thermalStatus'])} · 调度 ${frame['governor'] ?? '—'}',
                  style: AppTextStyle.footnote.of(context).copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                if (!store.rootAvailable && !store.shizukuAuthorized) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () async {
                          final msg = await store.oneClickAuth();
                          showMioBanner(msg, level: bannerLevelFromMessage(msg));
                        },
                        child: const Text('一键提权'),
                      ),
                      TextButton(
                        onPressed: () => showMioOnboardingSheet(context, store),
                        child: const Text('提权与保活指引'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          mioArt('mio_dashboard.png', size: 92, enabled: store.showArtwork),
        ],
      ),
    );

    return MioPageScaffold(
      title: 'Mio Monitor',
      store: store,
      onRefresh: () => store.refresh(force: true),
      actions: [
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: '刷新与工具',
          isLoading: store.refreshing,
          onPressed: () => store.refresh(force: true),
          menuItems: () => [
            PopupMenuItem(
              label: '立即强制刷新',
              onPressed: () => store.refresh(force: true),
            ),
            PopupMenuItem(
              label: '全量传感器实时数据',
              onPressed: () {
                final ctx = mioRootNavigatorKey.currentContext;
                if (ctx != null) BaseNavigator.push<void>(ctx, SensorsPage(store: store));
              },
            ),
            PopupMenuItem(
              label: '提权与保活上手指引',
              onPressed: () {
                final ctx = mioRootNavigatorKey.currentContext;
                if (ctx != null) showMioOnboardingSheet(ctx, store);
              },
            ),
            PopupMenuItem(
              label: '导出 CSV 报告',
              onPressed: () async {
                final msg = await store.exportCsv();
                showMioBanner(msg, level: bannerLevelFromMessage(msg));
              },
            ),
          ],
        ),
      ],
      banner: null,
      children: [
        heroBanner,
        if (store.isDemo) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '当前运行于桌面预览环境，正在展示内置高仿真动态硬件数据。',
              style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
        const SizedBox(height: 16),

        HeroMetricCard(
          title: 'CPU 总负载',
          value: fmtNum(cpu),
          unit: '%',
          glyph: AppGlyphs.cpu,
          accent: scheme.primary,
          caption: '峰值频率 ${maxFreqMhz > 0 ? (maxFreqMhz / 1000).toStringAsFixed(2) : '—'} GHz · 负载均值 ${frame['loadStr'] ?? '—'}',
          onPressed: () => onSwitchTab(MioTab.performance),
          contextMenuItems: [
            PopupMenuItem(label: '立即强制刷新', onPressed: () => store.refresh(force: true)),
            copyButton('复制 CPU 摘要', 'CPU 负载 ${fmtNum(cpu)}%，峰值频率 ${fmtNum(maxFreqMhz, 0)} MHz，调度 ${frame['governor'] ?? '—'}'),
            PopupMenuItem(label: '进入性能详情', onPressed: () => onSwitchTab(MioTab.performance)),
          ],
          chart: SizedBox(
            height: 64,
            child: LineChart(
              values: store.histDoubles('cpuTotal'),
              revision: store.frameTick,
              capacity: 60,
              minScale: 30,
              color: scheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 12),

        SectionCard(
          title: '核心占用分布',
          trailing: statusPill(context, '实时', scheme.primary),
          onPressed: () => onSwitchTab(MioTab.performance),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProportionBar(segments: _clusterProportions(context)),
              const SizedBox(height: 10),
              _clusterLegend(context),
            ],
          ),
        ),
        const SizedBox(height: 12),

        miniRow(
          MiniStatCard(
            label: 'GPU 负载',
            value: fmtNum(gpuBusy, 0),
            unit: '%',
            glyph: AppGlyphs.speed,
            accent: scheme.secondary,
            caption: '${gpuMhz != null ? '${gpuMhz.toStringAsFixed(0)} MHz' : '—'} · ${fmtNum(gpuTemp)}°C',
            onPressed: () => onSwitchTab(MioTab.performance),
          ),
          MiniStatCard(
            label: '内存占用',
            value: fmtNum(memUsed, 1),
            unit: '%',
            glyph: AppGlyphs.memory,
            accent: scheme.tertiary,
            caption: '可用 ${fmtNum(asDouble(mem?['availGB']), 2)} / ${fmtNum(asDouble(mem?['totalGB']), 2)} GB',
            onPressed: () => _showMemorySheet(context),
          ),
        ),
        const SizedBox(height: 12),

        miniRow(
          MiniStatCard(
            label: '电池功率',
            value: power != null ? power.abs().toStringAsFixed(1) : '—',
            unit: 'W',
            glyph: charging ? MioGlyphs.batteryBolt : MioGlyphs.battery,
            accent: charging ? scheme.primary : batteryColorOf(context, soc),
            caption: '${charging ? '充电中' : '放电中'} · SOC ${soc != null ? soc.toStringAsFixed(0) : '—'}%',
            onPressed: () => onSwitchTab(MioTab.battery),
          ),
          MiniStatCard(
            label: '最高温度',
            value: fmtNum(maxT, 1),
            unit: '°C',
            glyph: MioGlyphs.thermometer,
            accent: tempColorOf(context, maxT),
            caption: '均值 ${fmtNum(avgT, 1)}°C · ${store.maxThermalName}',
            onPressed: () => onSwitchTab(MioTab.thermal),
          ),
        ),

        generateSection(
          title: '快捷面板',
          items: [
            MioListItem(
              leading: const GlyphIcon(MioGlyphs.thermometer),
              title: const Text('最热传感器 Top 5'),
              subtitle: Text(_topThermalSummary(), maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => onSwitchTab(MioTab.thermal),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.radar),
              title: const Text('全量系统传感器'),
              subtitle: const Text('加速度计、陀螺仪、磁力计、光感、气压等实时数值'),
              onTap: () => BaseNavigator.push<void>(context, SensorsPage(store: store)),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.export),
              title: const Text('导出 CSV 监测报告'),
              subtitle: const Text('META / RAW / RENDERED 三段格式，存入系统下载目录'),
              onTap: () async {
                final msg = await store.exportCsv();
                showMioBanner(msg, level: bannerLevelFromMessage(msg));
              },
            ),
          ],
          last: true,
        ),
      ],
    );
  }

  Color _privColor(BuildContext context) {
    if (store.rootAvailable) return context.colorScheme.primary;
    if (store.shizukuAuthorized) return context.colorScheme.secondary;
    return context.colorScheme.tertiary;
  }

  double _maxFreq(MioStore store) {
    double maxM = 0;
    for (final c in store.cores) {
      final f = asDouble(c['freqMHz']);
      if (f != null && f > maxM) maxM = f;
    }
    return maxM;
  }

  String _topThermalSummary() {
    final sorted = List<Map<String, dynamic>>.from(store.thermalAll)
      ..sort((a, b) => (asDouble(b['tempC']) ?? 0).compareTo(asDouble(a['tempC']) ?? 0));
    if (sorted.isEmpty) return '暂无热区数据';
    return sorted
        .take(5)
        .map((t) => '${t['name']}: ${fmtNum(asDouble(t['tempC']), 1)}°C')
        .join('  ·  ');
  }

  List<({int value, Color color})> _clusterProportions(BuildContext context) {
    final scheme = context.colorScheme;
    final clusters = <String, double>{};
    final counts = <String, int>{};
    for (final c in store.cores) {
      final label = c['clusterLabel']?.toString() ?? 'Cluster ${c['cluster']}';
      counts[label] = (counts[label] ?? 0) + 1;
      final idx = asInt(c['index']) ?? 0;
      final busy = store.corePercentAt(idx) ?? asDouble(c['percent']) ?? 0;
      clusters[label] = (clusters[label] ?? 0) + busy;
    }
    final palette = <Color>[scheme.primary, scheme.secondary, scheme.tertiary, scheme.error];
    var i = 0;
    final out = <({int value, Color color})>[];
    for (final entry in clusters.entries) {
      final n = counts[entry.key] ?? 1;
      final avg = (entry.value / n).round().clamp(0, 100);
      if (avg > 0) out.add((value: avg, color: palette[i % palette.length]));
      i++;
    }
    if (out.isEmpty) out.add((value: 1, color: scheme.surfaceContainerHighest));
    return out;
  }

  Widget _clusterLegend(BuildContext context) {
    final scheme = context.colorScheme;
    final labels = <String>[];
    for (final c in store.cores) {
      final label = c['clusterLabel']?.toString() ?? 'Cluster ${c['cluster']}';
      if (!labels.contains(label)) labels.add(label);
    }
    final palette = <Color>[scheme.primary, scheme.secondary, scheme.tertiary, scheme.error];
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (var i = 0; i < labels.length; i++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: ShapeDecoration(
                  color: palette[i % palette.length],
                  shape: AppShape.all(AppCorner.full),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                labels[i],
                style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
      ],
    );
  }

  void _showMemorySheet(BuildContext context) {
    final mem = store.mem;
    showSnapSheet<void>(
      context,
      builder: (context, controller) {
        return MioPageScaffold(
          title: '内存详情',
          store: store,
          children: [
            SectionCard(
              title: '内存使用占比',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${fmtNum(asDouble(mem?['usedPercent']), 1)}%',
                    style: AppTextStyle.display.of(context, emphasized: true).toTabular,
                  ),
                  const SizedBox(height: 14),
                  LinearProgressIndicator(value: ((asDouble(mem?['usedPercent']) ?? 0) / 100).clamp(0.0, 1.0)),
                  const SizedBox(height: 8),
                  Text(
                    '已用 ${fmtNum((asDouble(mem?['totalGB']) ?? 0) - (asDouble(mem?['availGB']) ?? 0), 2)} GB / 总计 ${fmtNum(asDouble(mem?['totalGB']), 2)} GB',
                    style: AppTextStyle.footnote.of(context).copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            generateSection(
              title: '内核 meminfo',
              items: [
                MioListItem(title: const Text('物理总容量'), trailing: Text('${fmtNum(asDouble(mem?['totalGB']), 2)} GB')),
                MioListItem(title: const Text('可用内存 MemAvailable'), trailing: Text('${fmtNum(asDouble(mem?['availGB']), 2)} GB')),
                MioListItem(title: const Text('空闲内存 MemFree'), trailing: Text('${fmtNum((asDouble(mem?['freeKB']) ?? 0) / 1048576, 2)} GB')),
                MioListItem(title: const Text('页缓存 Cached'), trailing: Text('${fmtNum((asDouble(mem?['cachedKB']) ?? 0) / 1048576, 2)} GB')),
                MioListItem(title: const Text('ZRAM / Swap 已用'), trailing: Text('${fmtNum(asDouble(mem?['swapUsedGB']), 2)} / ${fmtNum(asDouble(mem?['swapTotalGB']), 2)} GB')),
                MioListItem(title: const Text('Swap 使用率'), trailing: Text('${fmtNum(asDouble(mem?['swapUsedPercent']), 1)}%')),
              ],
              last: true,
            ),
          ],
        );
      },
    );
  }
}

String _thermalLabel(dynamic raw) {
  switch (asInt(raw) ?? 0) {
    case 0:
      return '正常 (0)';
    case 1:
      return '轻度 (1)';
    case 2:
      return '中度 (2)';
    case 3:
      return '重度 (3)';
    case 4:
      return '严重 (4)';
    default:
      return '紧急';
  }
}
