import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_widgets.dart';

/// 温度页（分支 ThermalScreen 布局）：
/// 1. 温度概览（最高结温 / 平均 + 外壳侧热敏；无热区时电池温度打底 + 待解锁提示）
/// 2. 距温度红线（官方热模块阈值 × HAL 当前温度比例条）
/// 3. 热缓解动作（thermalStatus 徽章 + 已触发 cooling 项 + 可展开全部 N 项）
/// 4. 分组热区（按 CPU/GPU/外壳/电池等分组，每组默认 Top-5 可展开）
/// 5. 全部 N 区 网格 + 底部色阶图例
class ThermalPage extends StatefulWidget {
  const ThermalPage({super.key, required this.store});

  final MioStore store;

  @override
  State<ThermalPage> createState() => _ThermalPageState();
}

class _ThermalPageState extends State<ThermalPage> {
  bool _showAllCooling = false;
  final Set<String> _expandedGroups = <String>{};
  bool _showAllZones = false;

  double? _halMatch(Map<String, dynamic> th, List<Map<String, dynamic>> hal) {
    final name = th['name']?.toString() ?? '';
    final type = th['type']?.toString() ?? '';
    for (final h in hal) {
      if (name.isNotEmpty && h['name'] == name) return asDouble(h['tempC']);
    }
    for (final h in hal) {
      if (type.isNotEmpty && h['type'].toString() == type) return asDouble(h['tempC']);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final store = widget.store;
    final f = store.frame;
    bool readableTemp(double? t) => t != null && t > 0 && t <= 150;
    // Reference branch v3.13 rule: sentinel / unreadable readings (<=0, NaN,
    // >150°C) never enter any list or count on the thermal page.
    final thermalAll = store.thermalAll
        .where((z) => readableTemp(asDouble(z['tempC'])))
        .toList(growable: false);
    Map<String, dynamic>? topZone;
    double? maxT;
    var tempSum = 0.0;
    for (final z in thermalAll) {
      final t = asDouble(z['tempC'])!;
      tempSum += t;
      if (maxT == null || t > maxT) {
        maxT = t;
        topZone = z;
      }
    }
    final avgT = thermalAll.isEmpty ? null : tempSum / thermalAll.length;
    // Only back-panel `skin*` thermistors count as shell temperature.
    double? shellT;
    String? shellName;
    for (final z in thermalAll) {
      final name = z['name']?.toString() ?? '';
      if (!name.startsWith('skin')) continue;
      final t = asDouble(z['tempC'])!;
      if (shellT == null || t > shellT) {
        shellT = t;
        shellName = name;
      }
    }
    final batT = asDouble(store.battery['tempC']);
    final tsRaw = asInt(f['thermalStatus']) ?? 0;
    final cooling = store.cooling.where((c) {
      final cur = asDouble(c['cur']);
      final max = asDouble(c['max']);
      return cur != null && max != null && max > 0;
    }).toList(growable: false);
    final activeCooling = cooling
        .where((c) => (asDouble(c['ratio']) ?? 0) > 0 || c['active'] == true)
        .toList(growable: false);
    final hal = store.halTemps
        .where((h) => readableTemp(asDouble(h['tempC'])))
        .toList(growable: false);

    // Thresholds + HAL matching: keep the highest cur/throttle representative
    // per category (CPU / GPU / 外壳 / 电池 / NPU), like the reference branch.
    const typeMap = <String, String>{
      'CPU': 'CPU',
      'GPU': 'GPU',
      'SKIN': '外壳',
      'BATTERY': '电池',
      'NPU': 'NPU',
    };
    final bestTh = <String, _ThRow>{};
    for (final th in store.thresholds) {
      final throttle = asDouble(th['throttleC']);
      if (throttle == null || throttle <= 0) continue;
      final label = typeMap[(th['type']?.toString() ?? '').toUpperCase()];
      if (label == null) continue;
      final cur = _halMatch(th, hal);
      if (!readableTemp(cur)) continue;
      final r = cur! / throttle;
      final prev = bestTh[label];
      if (prev == null || r > prev.cur / prev.throttle) {
        bestTh[label] = _ThRow(label: label, cur: cur, throttle: throttle);
      }
    }
    final thRows = bestTh.values.toList()
      ..sort((a, b) => (b.cur / b.throttle).compareTo(a.cur / a.throttle));

    // Group zones (reference branch canonical group order)
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final z in thermalAll) {
      final g = mioZoneGroupOf(z['name']?.toString() ?? '');
      groups.putIfAbsent(g, () => <Map<String, dynamic>>[]).add(z);
    }
    for (final g in groups.keys) {
      groups[g]!.sort((a, b) {
        final d = (asDouble(b['tempC']) ?? 0).compareTo(asDouble(a['tempC']) ?? 0);
        if (d != 0) return d;
        return (asInt(a['id']) ?? 0).compareTo(asInt(b['id']) ?? 0);
      });
    }
    const groupOrder = <String>['CPU', 'GPU', 'NPU / 内存 / 多媒体', '射频 / 充电 / 外壳', '其他'];
    final orderedGroups = <MapEntry<String, List<Map<String, dynamic>>>>[
      for (final k in groupOrder)
        if (groups.containsKey(k)) MapEntry<String, List<Map<String, dynamic>>>(k, groups[k]!),
      for (final e in groups.entries)
        if (!groupOrder.contains(e.key)) e,
    ];

    return MioPageScaffold(
      title: '温度',
      store: store,
      useShellTopBar: true,
      children: [
        PageTitleHeader(
          title: '温度',
          subtitle: thermalAll.isEmpty ? '电池打底 · 待授权' : '结温 · 外壳 · ${thermalAll.length} 区有效',
          artAsset: 'mio_thermal.png',
          showArtwork: store.showArtwork,
        ),

        // ① 温度概览
        SectionCard(
          title: maxT != null ? '温度概览' : '电池温度',
          subtitle: maxT != null ? '有效温区 ${thermalAll.length} 个' : '未解锁全部内核热区',
          trailing: TagBadge(
            label: store.rootAvailable ? 'R' : (store.shizukuAuthorized ? 'S' : '只读'),
            color: scheme.primary,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (maxT != null)
                Row(
                  children: [
                    Expanded(
                      child: MetricCell(
                        label: '最高结温',
                        value: maxT.toStringAsFixed(1),
                        unit: '°C',
                        sub: topZone?['name']?.toString() ?? '—',
                        color: mioTempColor(context, maxT),
                      ),
                    ),
                    Expanded(
                      child: MetricCell(
                        label: '平均',
                        value: avgT != null ? avgT.toStringAsFixed(1) : '—',
                        unit: '°C',
                        sub: '全有效热区均值',
                        valueFontSize: 28,
                      ),
                    ),
                  ],
                )
              else
                MetricCell(
                  label: '电池温度（免提权打底）',
                  value: batT?.toStringAsFixed(1) ?? '—',
                  unit: '°C',
                  sub: '授权后可查看 CPU / GPU 内核结温',
                  color: mioTempColor(context, batT),
                ),
              if (shellT != null) ...[
                const SizedBox(height: 10),
                const Divider(height: 10, thickness: 1),
                InfoRow(label: '外壳侧最高', value: shellT.toStringAsFixed(1), unit: '°C', color: mioTempColor(context, shellT)),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('热敏源 ${shellName ?? 'skin'} · 背板热敏电阻近似',
                      style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant)),
                ),
              ] else if (maxT == null) ...[
                const SizedBox(height: 12),
                Text('全部热区 未解锁 — 在右上角设置中授予 Shizuku 或 Root 权限查看。',
                    style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),

        // ② 距温度红线
        if (thRows.isNotEmpty)
          SectionCard(
            title: '距温度红线',
            subtitle: '官方热模块阈值',
            child: Column(
              children: [
                for (final r in thRows)
                  BarRow(
                    name: r.label,
                    frac: (r.cur / r.throttle).clamp(0.0, 1.0),
                    value: '${r.cur.toStringAsFixed(1)}/${r.throttle.toStringAsFixed(0)}°',
                    color: mioTempColor(context, r.cur),
                    nameWidth: 96,
                  ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('右侧数值为 当前°C / 红线°C，进度条越接近满格越接近降频阈值',
                      style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant)),
                ),
              ],
            ),
          ),

        // ③ 热缓解动作
        SectionCard(
          title: '热缓解动作',
          subtitle: 'Cooling device 状态',
          trailing: TagBadge(
            label: mioThermalStatusText(tsRaw),
            color: tsRaw == 0 ? const Color(0xFF18A957) : (tsRaw == 1 ? const Color(0xFFE8930C) : const Color(0xFFE5484D)),
          ),
          child: Column(
            children: [
              if (activeCooling.isEmpty && !_showAllCooling)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    cooling.isEmpty ? '未读取到 cooling device 节点' : '当前无触发中的热缓解设备',
                    style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant),
                  ),
                )
              else ...[
                for (final c in activeCooling)
                  BarRow(
                    name: mioCoolingZh(c['name']?.toString() ?? ''),
                    frac: asDouble(c['ratio']) ?? ((asDouble(c['cur']) ?? 0) / ((asDouble(c['max']) ?? 1).toDouble().clamp(1, 1000))),
                    value: '${c['cur'] ?? 0}/${c['max'] ?? 0}',
                    color: (asDouble(c['ratio']) ?? 0) > 0 ? const Color(0xFFE8930C) : scheme.onSurfaceVariant,
                    nameWidth: 138,
                  ),
                MioUnfold(
                  open: _showAllCooling,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final c in cooling.where((e) => !activeCooling.contains(e)))
                        BarRow(
                          name: mioCoolingZh(c['name']?.toString() ?? ''),
                          frac: asDouble(c['ratio']) ?? ((asDouble(c['cur']) ?? 0) / ((asDouble(c['max']) ?? 1).toDouble().clamp(1, 1000))),
                          value: '${c['cur'] ?? 0}/${c['max'] ?? 0}',
                          color: (asDouble(c['ratio']) ?? 0) > 0 ? const Color(0xFFE8930C) : scheme.onSurfaceVariant,
                          nameWidth: 138,
                        ),
                    ],
                  ),
                ),
              ],
              if (cooling.isNotEmpty) ...[
                const SizedBox(height: 8),
                PressSurface(
                  fill: Colors.transparent,
                  shape: AppShape.all(10),
                  onPressed: () => setState(() => _showAllCooling = !_showAllCooling),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Center(
                      child: Text(
                        _showAllCooling ? '收起未触发项' : '查看全部 ${cooling.length} 项 · ${(cooling.length - activeCooling.length)} 项未触发',
                        style: AppTextStyle.footnote.of(context, emphasized: true).copyWith(color: scheme.primary),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // ④ 分组热区 Top-5 可展开
        ...[
          for (final g in orderedGroups)
            SectionCard(
              title: g.key,
              subtitle: '${g.value.length} 个热区',
              trailing: g.value.length > 5
                  ? PressSurface(
                      fill: scheme.primary.opacity10,
                      shape: AppShape.all(10),
                      onPressed: () {
                        setState(() {
                          if (_expandedGroups.contains(g.key)) {
                            _expandedGroups.remove(g.key);
                          } else {
                            _expandedGroups.add(g.key);
                          }
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Text(
                          _expandedGroups.contains(g.key) ? '收起' : '展开全部',
                          style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(color: scheme.primary),
                        ),
                      ),
                    )
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final z in g.value.take(5))
                    BarRow(
                      name: mioZoneNameZh(z['name']?.toString() ?? 'zone'),
                      frac: (((asDouble(z['tempC']) ?? 20) - 20) / 30).clamp(0.0, 1.0),
                      value: '${(asDouble(z['tempC']) ?? 0).toStringAsFixed(1)}°',
                      color: mioTempColor(context, asDouble(z['tempC'])),
                      nameWidth: 136,
                    ),
                  if (g.value.length > 5)
                    MioUnfold(
                      open: _expandedGroups.contains(g.key),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final z in g.value.skip(5))
                            BarRow(
                              name: mioZoneNameZh(z['name']?.toString() ?? 'zone'),
                              frac: (((asDouble(z['tempC']) ?? 20) - 20) / 30).clamp(0.0, 1.0),
                              value: '${(asDouble(z['tempC']) ?? 0).toStringAsFixed(1)}°',
                              color: mioTempColor(context, asDouble(z['tempC'])),
                              nameWidth: 136,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],

        // ⑤ 全部 N 区 网格
        SectionCard(
          title: '全部 ${thermalAll.length} 区',
          subtitle: '只显示可读温度 · 20–50°C 色阶',
          trailing: thermalAll.length > 48
              ? PressSurface(
                  fill: scheme.primary.opacity10,
                  shape: AppShape.all(10),
                  onPressed: () => setState(() => _showAllZones = !_showAllZones),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      _showAllZones ? '收起' : '全部显示',
                      style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(color: scheme.primary),
                    ),
                  ),
                )
              : null,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final z in (_showAllZones ? thermalAll : thermalAll.take(48)))
                Container(
                  width: 102,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  decoration: BoxDecoration(
                    color: mioTempColor(context, asDouble(z['tempC'])).opacity10,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mioZoneNameZh(z['name']?.toString() ?? 'zone'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant, fontSize: 10),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${(asDouble(z['tempC']) ?? 0).toStringAsFixed(1)}°',
                        style: AppTextStyle.subheadline.of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: mioTempColor(context, asDouble(z['tempC']))),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // 色阶图例
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFFE5484D), shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Text('≥42°C 红', style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(width: 14),
              Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFFE8930C), shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Text('≥36°C 橙', style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(width: 14),
              Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFF18A957), shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Text('其余绿', style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ThRow {
  _ThRow({required this.label, required this.cur, required this.throttle});

  final String label;
  final double cur;
  final double throttle;
}
