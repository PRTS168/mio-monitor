import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

class PerformancePage extends StatefulWidget {
  const PerformancePage({super.key, required this.store});

  final MioStore store;

  @override
  State<PerformancePage> createState() => _PerformancePageState();
}

class _PerformancePageState extends State<PerformancePage> {
  String _view = 'cpu';

  List<double> _coreFreqSeries(int coreIndex) {
    final raw = asList(widget.store.hist['freq']);
    if (coreIndex < 0 || coreIndex >= raw.length) return const <double>[];
    return asList(raw[coreIndex]).map((e) => asDouble(e) ?? 0).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return MioPageScaffold(
      title: '性能监控',
      store: store,
      onRefresh: () => store.refresh(force: true),
      actions: [
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: '快速采样',
          onPressed: () => store.refresh(force: false),
          menuItems: () => [
            PopupMenuItem(label: '快速刷新一次', onPressed: () => store.refresh(force: false)),
            PopupMenuItem(label: '深度强制采样', onPressed: () => store.refresh(force: true)),
            PopupMenuItem(
              label: '刷新 Shizuku 权限',
              onPressed: () async {
                await store.requestShizukuPermission();
                showMioBanner('已请求 Shizuku 授权状态刷新', level: BannerLevel.info);
              },
            ),
          ],
        ),
      ],
      children: [
        SegmentedControl<String>(
          segments: const [
            ('cpu', 'CPU'),
            ('gpu', 'GPU'),
            ('cluster', '调度与簇'),
          ],
          value: _view,
          onChanged: (v) => setState(() => _view = v),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.985, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: _view == 'cpu'
              ? _buildCpuView(context, key: const ValueKey<String>('view_cpu'))
              : _view == 'gpu'
                  ? _buildGpuView(context, key: const ValueKey<String>('view_gpu'))
                  : _buildClusterView(context, key: const ValueKey<String>('view_cluster')),
        ),
      ],
    );
  }

  Widget _buildCpuView(BuildContext context, {required Key key}) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final cpu = asDouble(store.frame['cpuTotalPercent']);
    final gpu = store.gpu;
    final cores = store.cores;

    // Group core indices by clusterLabel preserving order.
    final groupOrder = <String>[];
    final groupCores = <String, List<int>>{};
    for (var i = 0; i < cores.length; i++) {
      final label = cores[i]['clusterLabel']?.toString() ??
          '簇 ${cores[i]['cluster'] ?? i}';
      if (!groupCores.containsKey(label)) groupOrder.add(label);
      groupCores.putIfAbsent(label, () => <int>[]).add(i);
    }

    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeroMetricCard(
          title: 'CPU 总占用率',
          value: fmtNum(cpu),
          unit: '%',
          glyph: AppGlyphs.cpu,
          accent: scheme.primary,
          caption: '负载 ${store.frame['loadStr'] ?? '—'} · 调度器 ${store.frame['governor'] ?? '—'} · 采样 ${store.frame['sampleMs'] ?? '—'} ms',
          contextMenuItems: [
            PopupMenuItem(
              label: '复制负载与调度信息',
              onPressed: () => copyMioText('CPU ${fmtNum(cpu)}%, governor=${store.frame['governor']}, loadavg=${store.frame['loadStr']}'),
            ),
          ],
          chart: SizedBox(
            height: 92,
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
        miniRow(
          MiniStatCard(
            label: 'GPU 联动负载',
            value: fmtNum(asDouble(gpu?['busyPercent']), 0),
            unit: '%',
            glyph: AppGlyphs.speed,
            accent: scheme.secondary,
            caption: '${fmtNum(asDouble(gpu?['freqMHz']), 0)} MHz',
          ),
          MiniStatCard(
            label: 'GPU 核心温度',
            value: fmtNum(asDouble(gpu?['temp0C']), 1),
            unit: '°C',
            glyph: MioGlyphs.thermometer,
            accent: tempColorOf(context, asDouble(gpu?['temp0C'])),
            caption: '状态 ${gpu?['tempState'] ?? '—'}',
          ),
        ),
        for (final groupName in groupOrder) ...[
          _buildCoreGroupSection(context, groupName, groupCores[groupName]!),
        ],
      ],
    );
  }

  Widget _buildCoreGroupSection(BuildContext context, String groupName, List<int> positions) {
    final store = widget.store;
    final scheme = context.colorScheme;
    double freqSum = 0;
    var freqCount = 0;
    for (final idx in positions) {
      final c = store.cores[idx];
      final f = asDouble(c['freqMHz']);
      if (f != null) {
        freqSum += f;
        freqCount++;
      }
    }
    final avgMhz = freqCount > 0 ? freqSum / freqCount : 0;

    return generateSection(
      title: '$groupName · 均频 ${avgMhz.toStringAsFixed(0)} MHz',
      items: [
        for (final idx in positions)
          Builder(
            builder: (context) {
              final c = store.cores[idx];
              final index = asInt(c['index']) ?? idx;
              final busy = store.corePercentAt(index);
              final freq = asDouble(c['freqMHz']);
              final maxFreq = asDouble(c['maxMHz']);
              return MioListItem.open(
                title: Text('CPU$index'),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '占用 ${fmtNum(busy, 0)}% · ${freq?.toStringAsFixed(0) ?? '—'} / ${maxFreq?.toStringAsFixed(0) ?? '—'} MHz',
                      style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 150,
                      child: LinearProgressIndicator(
                        value: (busy ?? 0) / 100,
                        minHeight: 3,
                      ),
                    ),
                  ],
                ),
                trailing: Text(
                  '${fmtNum(freq, 0)} MHz',
                  style: AppTextStyle.footnote.of(context, emphasized: true).toTabular,
                ),
                builder: (_) => _CoreDetailPage(
                  store: store,
                  coreIndex: index,
                  label: 'CPU$index · $groupName',
                  series: _coreFreqSeries(index),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildGpuView(BuildContext context, {required Key key}) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final gpu = store.gpu;
    final busy = asDouble(gpu?['busyPercent']);
    final mhz = asDouble(gpu?['freqMHz']);
    final t0 = asDouble(gpu?['temp0C']);
    final t1 = asDouble(gpu?['temp1C']);
    final gpuTempHist = store.histDoubles('gpuTemp');
    final gpuBusyHist = store.histDoubles('gpuBusy');

    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeroMetricCard(
          title: 'GPU 负载',
          value: fmtNum(busy, 1),
          unit: '%',
          glyph: AppGlyphs.speed,
          accent: scheme.secondary,
          caption: '当前频率 ${fmtNum(mhz, 0)} MHz · ${gpu?['freqState'] ?? gpu?['freqNode'] ?? '未知频率节点'}',
          chart: SizedBox(
            height: 96,
            child: LineChart(
              values: gpuBusyHist,
              revision: store.frameTick,
              capacity: 60,
              minScale: 30,
              color: scheme.secondary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        miniRow(
          MiniStatCard(
            label: 'GPU 频率',
            value: fmtNum(mhz, 0),
            unit: 'MHz',
            glyph: AppGlyphs.speed,
            accent: scheme.primary,
            caption: '原始 ${gpu?['freqRaw'] ?? '—'}',
          ),
          MiniStatCard(
            label: 'GPU 温度',
            value: fmtNum(t0, 1),
            unit: '°C',
            glyph: MioGlyphs.thermometer,
            accent: tempColorOf(context, t0),
            caption: '第二节点 ${fmtNum(t1, 1)}°C',
          ),
        ),
        const SizedBox(height: 12),
        ChartCard(
          title: 'GPU 温度趋势',
          values: gpuTempHist,
          capacity: 60,
          minScale: 45,
          color: tempColorOf(context, t0),
          revision: store.frameTick,
          valueText: '${fmtNum(t0, 1)} °C',
        ),
        generateSection(
          title: 'GPU 节点详情',
          items: [
            MioListItem(title: const Text('频率节点路径'), trailing: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: Text('${gpu?['freqNode'] ?? '未获取（需提权）'}', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end))),
            MioListItem(title: const Text('频率状态'), trailing: Text('${gpu?['freqState'] ?? '—'}')),
            MioListItem(title: const Text('温度状态'), trailing: Text('${gpu?['tempState'] ?? '—'}')),
            MioListItem(
              title: const Text('读取权限提示'),
              subtitle: Text(store.rootAvailable || store.shizukuAuthorized ? '已具备增强权限，可读取 GPU 底层节点' : '免提权模式下部分 GPU 节点受 SELinux 限制'),
            ),
          ],
          last: true,
        ),
      ],
    );
  }

  Widget _buildClusterView(BuildContext context, {required Key key}) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final frame = store.frame;

    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('调度与提权引擎', style: AppTextStyle.headline.of(context, emphasized: true)),
                    const SizedBox(height: 6),
                    Text(
                      'governor: ${frame['governor'] ?? '—'} · 间隔 ${frame['sampleMs'] ?? '—'} ms',
                      style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              mioArt('mio_cpu.png', size: 66, enabled: store.showArtwork),
            ],
          ),
        ),
        generateSection(
          title: '运行与提权状态',
          items: [
            MioListItem(
              title: const Text('Root 权限'),
              trailing: statusPill(context, store.rootAvailable ? '已授权' : '未获取', store.rootAvailable ? scheme.primary : scheme.onSurfaceVariant),
            ),
            MioListItem(
              title: const Text('Shizuku 授权'),
              trailing: statusPill(context, store.shizukuAuthorized ? '已授权' : '未授权', store.shizukuAuthorized ? scheme.primary : scheme.onSurfaceVariant),
            ),
            MioListItem(
              title: const Text('Shizuku 服务在线'),
              trailing: statusPill(context, store.shizukuServiceUp ? '在线' : '离线', store.shizukuServiceUp ? scheme.primary : scheme.onSurfaceVariant),
            ),
            MioListItem(
              title: const Text('启动 Shizuku 应用'),
              onTap: () async {
                final r = await store.launchShizuku();
                if (r != null && '$r'.isNotEmpty && r != true) {
                  showMioBanner('$r', level: BannerLevel.info);
                }
              },
            ),
          ],
        ),
        generateSection(
          title: '核心簇详情',
          items: [
            for (final cluster in _clustersOf(store.cores)) _buildClusterRow(context, cluster),
          ],
          last: true,
        ),
      ],
    );
  }

  List<Map<String, dynamic>> _clustersOf(List<Map<String, dynamic>> cores) {
    final out = <String, List<Map<String, dynamic>>>{};
    for (final c in cores) {
      final label = c['clusterLabel']?.toString() ?? '簇 ${c['cluster'] ?? ''}';
      out.putIfAbsent(label, () => <Map<String, dynamic>>[]).add(c);
    }
    return [
      for (final entry in out.entries)
        <String, dynamic>{'label': entry.key, 'cores': entry.value},
    ];
  }

  Widget _buildClusterRow(BuildContext context, Map<String, dynamic> cluster) {
    final store = widget.store;
    final label = cluster['label'] as String;
    final list = (cluster['cores'] as List).cast<Map<String, dynamic>>();
    double fSum = 0;
    double bSum = 0;
    double maxCap = 0;
    for (final c in list) {
      fSum += asDouble(c['freqMHz']) ?? 0;
      maxCap = maxCap < (asDouble(c['maxMHz']) ?? 0) ? (asDouble(c['maxMHz']) ?? 0) : maxCap;
      bSum += store.corePercentAt(asInt(c['index']) ?? 0) ?? 0;
    }
    final avgF = list.isEmpty ? 0.0 : fSum / list.length;
    final avgB = list.isEmpty ? 0.0 : bSum / list.length;
    return MioListItem(
      title: Text(label),
      subtitle: Text('${list.length} 核 · 均频 ${avgF.toStringAsFixed(0)} / ${maxCap.toStringAsFixed(0)} MHz · 均占用 ${avgB.toStringAsFixed(0)}%'),
      trailing: Text('${avgB.toStringAsFixed(0)}%', style: AppTextStyle.body.of(context, emphasized: true).toTabular),
      onTap: () => _showClusterSheet(context, label, list),
    );
  }

  void _showClusterSheet(BuildContext context, String label, List<Map<String, dynamic>> cores) {
    final store = widget.store;
    showSnapSheet<void>(
      context,
      builder: (context, controller) {
        return AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            return MioPageScaffold(
              title: label,
              store: store,
              children: [
                ChartCard(
                  title: '首核频率实时曲线',
                  values: _coreFreqSeries(asInt(cores.first['index']) ?? 0),
                  capacity: 60,
                  minScale: 2500,
                  color: context.colorScheme.primary,
                  revision: store.frameTick,
                  valueText: '${fmtNum(asDouble(cores.first['freqMHz']), 0)} MHz',
                ),
                generateSection(
                  title: '簇内核心实时状态',
                  items: [
                    for (final c in cores)
                      MioListItem(
                        title: Text('CPU${c['index']}'),
                        subtitle: Text('频率 ${fmtNum(asDouble(c['freqMHz']), 0)} / ${fmtNum(asDouble(c['maxMHz']), 0)} MHz'),
                        trailing: Text('${fmtNum(store.corePercentAt(asInt(c['index']) ?? 0), 0)}%', style: AppTextStyle.body.of(context, emphasized: true).toTabular),
                      ),
                  ],
                  last: true,
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _CoreDetailPage extends StatelessWidget {
  const _CoreDetailPage({
    required this.store,
    required this.coreIndex,
    required this.label,
    required this.series,
  });

  final MioStore store;
  final int coreIndex;
  final String label;
  final List<double> series;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    Map<String, dynamic>? coreMap;
    for (final c in store.cores) {
      if ((asInt(c['index']) ?? -1) == coreIndex) {
        coreMap = c;
        break;
      }
    }
    final busy = store.corePercentAt(coreIndex);
    final freq = asDouble(coreMap?['freqMHz']);
    final maxM = asDouble(coreMap?['maxMHz']);
    final freqKHz = asInt(coreMap?['freqKHz']);

    return MioPageScaffold(
      title: 'CPU$coreIndex',
      store: store,
      onRefresh: () => store.refresh(force: true),
      children: [
        HeroMetricCard(
          title: label,
          value: fmtNum(freq, 0),
          unit: 'MHz',
          glyph: AppGlyphs.cpu,
          accent: scheme.primary,
          caption: '实时占用 ${fmtNum(busy, 1)}% · 硬件上限 ${fmtNum(maxM, 0)} MHz',
          chart: SizedBox(
            height: 150,
            child: LineChart(
              values: series,
              revision: store.frameTick,
              capacity: 60,
              minScale: 2500,
              color: scheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        miniRow(
          MiniStatCard(
            label: '当前占用率',
            value: fmtNum(busy, 1),
            unit: '%',
            accent: scheme.secondary,
          ),
          MiniStatCard(
            label: '原始频率 kHz',
            value: freqKHz != null ? '$freqKHz' : '—',
            accent: scheme.tertiary,
          ),
        ),
        generateSection(
          title: 'sysfs 节点信息',
          items: [
            MioListItem(title: const Text('核心编号'), trailing: Text('cpu$coreIndex')),
            MioListItem(title: const Text('簇归属'), trailing: Text('${coreMap?['clusterLabel'] ?? coreMap?['cluster'] ?? '—'}')),
            MioListItem(title: const Text('颜色角色'), trailing: Text('${coreMap?['colorRole'] ?? '—'}')),
            MioListItem(title: const Text('最大频率 MHz'), trailing: Text(fmtNum(maxM, 0))),
          ],
          last: true,
        ),
      ],
    );
  }
}
