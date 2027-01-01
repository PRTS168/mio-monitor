import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/mio_widgets.dart';

/// CPU 独立专页（分支 CpuScreen 布局）：
/// 1. 总占用 Hero 卡
/// 2. 核心频率卡（多核曲线 + 每核频率条 + 簇图例）
/// 3. 分核占用卡（corePercent 每核条 + 簇图例）
/// 4. 频率停留 time_in_state 柱图（簇切换胶囊 + 当前频率高亮）
/// 5. 调度与限频卡（governor、各簇上限、降频事件）
class CpuPage extends StatefulWidget {
  const CpuPage({super.key, required this.store, required this.onOpenSettings});

  final MioStore store;
  final VoidCallback onOpenSettings;

  @override
  State<CpuPage> createState() => _CpuPageState();
}

class _CoreItem {
  _CoreItem({
    required this.index,
    required this.clusterIdx,
    required this.clusterLabel,
    required this.shortLabel,
    required this.role,
    required this.color,
    this.freqMHz,
    this.maxMHz,
    this.busy,
    required this.hist,
  });

  final int index;
  final int clusterIdx;
  final String clusterLabel;
  final String shortLabel;
  final String role;
  final Color color;
  final int? freqMHz;
  final int? maxMHz;
  final double? busy;
  final List<double> hist;
}

class _CpuPageState extends State<CpuPage> {
  int _tisCore = 0;
  final Map<int, List<Map<String, dynamic>>> _tisByCore =
      <int, List<Map<String, dynamic>>>{};
  Timer? _tisTimer;
  int _tisReq = 0;
  bool _sampling = true;

  @override
  void initState() {
    super.initState();
    _tisCore =
        asInt(
          widget.store.cores.isNotEmpty ? widget.store.cores.first['index'] : 0,
        ) ??
        0;
    unawaited(_loadTis());
    _tisTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && _sampling) unawaited(_loadTis());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active =
        PageActivityScope.isActiveOf(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    final resumed = active && !_sampling;
    _sampling = active;
    if (resumed) unawaited(_loadTis());
  }

  Future<void> _loadTis() async {
    final core = _tisCore;
    final req = ++_tisReq;
    try {
      final rows = await widget.store.getTimeInState(core);
      if (!mounted || req != _tisReq) return;
      setState(() => _tisByCore[core] = rows);
    } catch (_) {
      // Keep the last rows for this core; next timer tick retries.
    }
  }

  @override
  void dispose() {
    _tisTimer?.cancel();
    super.dispose();
  }

  String _shortCluster(String raw) {
    if (raw.contains('·')) return raw.split('·').last.trim();
    return raw;
  }

  List<_CoreItem> _buildCores() {
    final f = widget.store.frame;
    final rawCores = asList(f['cores']);
    final corePct = asList(f['corePercent']);
    final histFreq = asList(asMap(f['hist'])['freq']);
    final out = <_CoreItem>[];
    for (int i = 0; i < rawCores.length; i++) {
      final m = asMap(rawCores[i]);
      final idx = asInt(m['index']) ?? i;
      final role = m['colorRole']?.toString() ?? '';
      final clLabel = m['clusterLabel']?.toString() ?? _shortCluster(role);
      out.add(
        _CoreItem(
          index: idx,
          clusterIdx: asInt(m['cluster']) ?? 0,
          clusterLabel: clLabel,
          shortLabel: _shortCluster(clLabel),
          role: role,
          color: mioRoleColor(
            context,
            role,
            fallbackIndex: asInt(m['cluster']) ?? i,
          ),
          freqMHz: asDouble(m['freqMHz'])?.toInt(),
          maxMHz: asDouble(m['maxMHz'])?.toInt(),
          busy: i < corePct.length
              ? asDouble(corePct[i])
              : asDouble(m['busyPercent']),
          hist: i < histFreq.length
              ? [
                  for (final v in asList(histFreq[i]))
                    asDouble(v)?.toDouble() ?? 0.0,
                ]
              : const <double>[],
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: widget.store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final scheme = context.colorScheme;
    final store = widget.store;
    final f = store.frame;
    final auth =
        store.shizukuAuthorized || store.shizukuActive || store.rootAvailable;
    final cores = _buildCores();
    final cpuTotal = asDouble(f['cpuTotalPercent']);
    final cpuHist = store.histDoubles('cpuTotal');
    final maxFreq = cores.fold<int>(
      1000,
      (a, c) => (c.maxMHz ?? 0) > a ? (c.maxMHz ?? 0) : a,
    );

    // Cluster aggregation
    final clMap = <int, _CoreItem>{};
    for (final c in cores) {
      final prev = clMap[c.clusterIdx];
      if (prev == null || (c.maxMHz ?? 0) > (prev.maxMHz ?? 0)) {
        clMap[c.clusterIdx] = c;
      }
    }

    final roles = <String, Color>{};
    for (final c in cores) {
      roles.putIfAbsent(c.shortLabel, () => c.color);
    }

    final tis = _tisByCore[_tisCore] ?? const <Map<String, dynamic>>[];
    final tisMaxRatio = tis.fold<double>(0.01, (a, r) {
      final v = asDouble(r['ratio']) ?? 0.0;
      return v > a ? v : a;
    });
    int currentTisFreq = 0;
    for (final c in cores) {
      if (c.index == _tisCore) currentTisFreq = c.freqMHz ?? 0;
    }

    return MioPageScaffold(
      title: 'CPU',
      store: store,
      useShellTopBar: true,
      onRefresh: () => store.refresh(force: true),
      children: [
        // ① 总占用
        SectionCard(
          title: 'CPU 总占用',
          subtitle: 'proc/stat 差分',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MetricCell(
                label: '总占用',
                value: cpuTotal == null ? '—' : cpuTotal.toStringAsFixed(1),
                unit: '%',
                sub: auth ? null : '授权后可读取 CPU 占用',
                color: scheme.onSurface,
                valueFontSize: 38,
              ),
              const SizedBox(height: 12),
              mioSparkline(
                values: cpuHist,
                color: scheme.onSurface,
                minScale: 100,
                capacity: 60,
                revision: store.frameTick,
              ),
            ],
          ),
        ),

        // ② 核心频率
        SectionCard(
          title: '核心频率',
          subtitle: '实时 · 60s',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cores.any((c) => c.hist.length >= 2)) ...[
                MultiLineChart(
                  series: [for (final c in cores) c.hist],
                  colors: [for (final c in cores) c.color],
                  height: 72,
                ),
                const SizedBox(height: 10),
              ],
              if (cores.isEmpty)
                Text(
                  '正在读取核心频率…',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                )
              else
                for (final c in cores)
                  BarRow(
                    name: 'C${c.index} · ${c.shortLabel}',
                    frac: c.maxMHz != null && c.maxMHz! > 0 && c.freqMHz != null
                        ? c.freqMHz! / c.maxMHz!
                        : (c.freqMHz ?? 0) / maxFreq,
                    value: c.freqMHz == null ? '—' : '${c.freqMHz} MHz',
                    color: c.color,
                    nameWidth: 106,
                  ),
              _LegendWrap(colors: roles),
              const SizedBox(height: 4),
              Text(
                '同簇核心共享频率域',
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),

        // ③ 分核占用
        SectionCard(
          title: '分核占用',
          subtitle: auth ? 'proc/stat · 实时' : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!auth)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '授权后可读取分核占用',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    PressSurface(
                      fill: scheme.onSurface.opacity10,
                      shape: AppShape.all(12),
                      onPressed: widget.onOpenSettings,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(
                          '前往设置授权',
                          style: AppTextStyle.footnote
                              .of(context, emphasized: true)
                              .copyWith(color: scheme.onSurface),
                        ),
                      ),
                    ),
                  ],
                )
              else if (cores.every((c) => c.busy == null))
                Text(
                  '内核未开放分核占用差分节点',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                )
              else
                for (final c in cores)
                  BarRow(
                    name: 'C${c.index} · ${c.shortLabel}',
                    frac: (c.busy ?? 0) / 100,
                    value: c.busy == null
                        ? '—'
                        : '${c.busy!.toStringAsFixed(0)}%',
                    color: c.color,
                    nameWidth: 106,
                  ),
              if (auth) _LegendWrap(colors: roles),
            ],
          ),
        ),

        // ④ 频率停留 time_in_state
        if (cores.isNotEmpty)
          SectionCard(
            title: '频率停留 · cpu$_tisCore',
            subtitle: 'time_in_state · 驻留时间分布',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final c in cores) ...[
                        PressSurface(
                          fill: c.index == _tisCore
                              ? scheme.onSurface.opacity15
                              : scheme.onSurface.opacity10,
                          shape: AppShape.all(14),
                          onPressed: () {
                            if (_tisCore == c.index) return;
                            setState(() {
                              _tisCore = c.index;
                            });
                            unawaited(_loadTis());
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Text(
                              'cpu${c.index}',
                              style: AppTextStyle.caption1
                                  .of(context, emphasized: c.index == _tisCore)
                                  .copyWith(
                                    color: c.index == _tisCore
                                        ? scheme.onSurface
                                        : scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FadeThroughBox(
                  alignment: Alignment.topLeft,
                  child: tis.isEmpty
                      ? SizedBox(
                          key: ValueKey<String>('tis_empty_$_tisCore'),
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                '正在读取该核心的频率驻留…',
                                style: AppTextStyle.footnote
                                    .of(context)
                                    .copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                        )
                      : SizedBox(
                          key: ValueKey<String>('tis_bars_$_tisCore'),
                          width: double.infinity,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height: 112,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    for (final r in tis) ...[
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            Text(
                                              '${((asDouble(r['ratio']) ?? 0) * 100).toStringAsFixed((asDouble(r['ratio']) ?? 0) > 0.1 ? 0 : 1)}',
                                              style: AppTextStyle.caption2
                                                  .of(context)
                                                  .copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                    fontSize: 9,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Expanded(
                                              child: LayoutBuilder(
                                                builder: (context, cons) {
                                                  final ratio =
                                                      ((asDouble(r['ratio']) ??
                                                                  0) /
                                                              tisMaxRatio)
                                                          .clamp(0.0, 1.0);
                                                  final h =
                                                      (cons.maxHeight * ratio)
                                                          .clamp(
                                                            3.0,
                                                            cons.maxHeight,
                                                          );
                                                  final isCur =
                                                      (asDouble(
                                                                r['freqMHz'],
                                                              )?.toInt() ??
                                                              0) ==
                                                          currentTisFreq &&
                                                      currentTisFreq > 0;
                                                  return Align(
                                                    alignment:
                                                        Alignment.bottomCenter,
                                                    child: Container(
                                                      height: h,
                                                      margin:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 1.5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: isCur
                                                            ? scheme.onSurface
                                                            : scheme
                                                                  .onSurface
                                                                  .opacity30,
                                                        borderRadius:
                                                            const BorderRadius.vertical(
                                                              top:
                                                                  Radius.circular(
                                                                    3,
                                                                  ),
                                                            ),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  for (final r in tis)
                                    Expanded(
                                      child: Text(
                                        '${asDouble(r['freqMHz'])?.toInt() ?? 0}',
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.clip,
                                        style: AppTextStyle.caption2
                                            .of(context)
                                            .copyWith(
                                              color: scheme.onSurfaceVariant,
                                              fontSize: 9,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '当前 ${currentTisFreq > 0 ? '$currentTisFreq MHz' : '—'} · 横轴 MHz，纵轴 %',
                                style: AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),

        // ⑤ 调度与限频
        SectionCard(
          title: '调度与限频',
          child: Column(
            children: [
              InfoRow(
                label: 'governor',
                value: f['governor']?.toString() ?? '—',
              ),
              for (final e in clMap.entries)
                InfoRow(
                  label: '${e.value.shortLabel} 上限',
                  value: e.value.maxMHz != null ? '${e.value.maxMHz} MHz' : '—',
                ),
              InfoRow(
                label: '降频事件',
                value: asInt(f['thermalStatus']) == null
                    ? '未知'
                    : asInt(f['thermalStatus'])! >= 2
                    ? '热限频中'
                    : '未报告热限频',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendWrap extends StatelessWidget {
  const _LegendWrap({required this.colors});

  final Map<String, Color> colors;

  @override
  Widget build(BuildContext context) {
    if (colors.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          for (final e in colors.entries)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: e.value,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  e.key,
                  style: AppTextStyle.caption2
                      .of(context)
                      .copyWith(color: context.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
