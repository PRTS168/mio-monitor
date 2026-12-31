import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';
import 'sensors_page.dart';

class ThermalPage extends StatefulWidget {
  const ThermalPage({super.key, required this.store});

  final MioStore store;

  @override
  State<ThermalPage> createState() => _ThermalPageState();
}

class _ThermalPageState extends State<ThermalPage> {
  String _filter = 'all';
  bool _sortByTemp = true;

  bool _matches(String name, double t) {
    switch (_filter) {
      case 'cpu':
        final l = name.toLowerCase();
        return l.contains('cpu') || l.contains('tsens') || l.contains('soc') || l.contains('cluster') || l.contains('core');
      case 'gpu':
        final l = name.toLowerCase();
        return l.contains('gpu') || l.contains('kgsl');
      case 'shell':
        final l = name.toLowerCase();
        return l.contains('skin') || l.contains('shell') || l.contains('case') || l.contains('board') || l.contains('battery') || l.contains('batt') || l.contains('热') || l.contains('外壳') || l.contains('电池');
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final maxT = store.maxThermalC;
    final avgT = asDouble(store.frame['thermalAvg']);
    final shell = store.shellMax;
    final shellT = asDouble(shell?['tempC']);

    final zones = store.thermalAll.where((z) => _matches('${z['name'] ?? ''}', asDouble(z['tempC']) ?? 0)).toList();
    zones.sort((a, b) {
      if (_sortByTemp) return (asDouble(b['tempC']) ?? 0).compareTo(asDouble(a['tempC']) ?? 0);
      return '${a['name']}'.compareTo('${b['name']}');
    });

    return MioPageScaffold(
      title: '温度与散热',
      store: store,
      onRefresh: () => store.refresh(force: true),
      actions: [
        IconButtonData(
          glyph: AppGlyphs.sort,
          tooltip: '排序与筛选',
          onPressed: null,
          menuItems: () => [
            PopupMenuItem(
              label: '按温度从高到低',
              checked: _sortByTemp,
              onPressed: () => setState(() => _sortByTemp = true),
            ),
            PopupMenuItem(
              label: '按名称排序',
              checked: !_sortByTemp,
              onPressed: () => setState(() => _sortByTemp = false),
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
                    Text('热管理与降频状态', style: AppTextStyle.headline.of(context, emphasized: true)),
                    const SizedBox(height: 6),
                    Text('共 ${store.thermalAll.length} 个温区 · ${store.cooling.length} 个散热设备', style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 6),
                    statusPill(context, '最高温区：${store.maxThermalName}', tempColorOf(context, maxT)),
                  ],
                ),
              ),
              mioArt('mio_thermal.png', size: 78, enabled: store.showArtwork),
            ],
          ),
        ),
        const SizedBox(height: 12),
        miniRow(
          MiniStatCard(
            label: '最高温',
            value: fmtNum(maxT, 1),
            unit: '°C',
            glyph: MioGlyphs.thermometer,
            accent: tempColorOf(context, maxT),
            caption: store.maxThermalName,
          ),
          MiniStatCard(
            label: '平均温',
            value: fmtNum(avgT, 1),
            unit: '°C',
            glyph: MioGlyphs.thermometer,
            accent: tempColorOf(context, avgT),
            caption: '全部温区均值',
          ),
        ),
        const SizedBox(height: 10),
        miniRow(
          MiniStatCard(
            label: '外壳温度',
            value: fmtNum(shellT, 1),
            unit: '°C',
            glyph: AppGlyphs.settings,
            accent: tempColorOf(context, shellT),
            caption: '${shell?['name'] ?? 'skin-therm'}',
          ),
          MiniStatCard(
            label: '热温度历史',
            value: fmtNum(store.histDoubles('temp').isEmpty ? null : store.histDoubles('temp').last, 1),
            unit: '°C',
            glyph: AppGlyphs.dataUsage,
            accent: scheme.primary,
            caption: '电池温度采样轨迹',
          ),
        ),
        const SizedBox(height: 12),
        ChartCard(
          title: '核心温度趋势',
          values: store.histDoubles('temp'),
          capacity: 60,
          minScale: 50,
          color: tempColorOf(context, maxT),
          revision: store.frameTick,
          valueText: '${fmtNum(store.histDoubles('temp').isEmpty ? null : store.histDoubles('temp').last, 1)} °C',
        ),

        if (store.cooling.isNotEmpty) ...[
          const SizedBox(height: 4),
          SectionCard(
            title: '散热与风扇档位',
            trailing: Text('${store.cooling.length} 组', style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in store.cooling.take(8)) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text('${c['name']} (#${c['id']})', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.subheadline.of(context)),
                            ),
                            Text('${c['cur']} / ${c['max']}', style: AppTextStyle.caption1.of(context).toTabular.copyWith(color: scheme.onSurfaceVariant)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(value: ((asDouble(c['ratio']) ?? 0) / ( (asDouble(c['ratio']) ?? 0) > 1.0 ? 100.0 : 1.0 )).clamp(0.0, 1.0), minHeight: 4),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        if (store.thresholds.isNotEmpty)
          generateSection(
            title: '降频与关机温度阈值',
            items: [
              for (final th in store.thresholds.take(10))
                MioListItem(
                  title: Text('${th['name']}'),
                  subtitle: Text('类型 ${th['type'] ?? '—'}'),
                  trailing: Text(
                    '${th['throttleC'] ?? '—'}° / ${th['shutdownC'] ?? '—'}°',
                    style: AppTextStyle.footnote.of(context, emphasized: true).toTabular,
                  ),
                ),
            ],
          ),

        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: SegmentedControl<String>(
            segments: const [
              ('all', '全部'),
              ('cpu', 'CPU/SoC'),
              ('gpu', 'GPU'),
              ('shell', '外壳/电池'),
            ],
            value: _filter,
            onChanged: (v) => setState(() => _filter = v),
          ),
        ),

        generateSection(
          title: '内核温区列表 (${zones.length})',
          actions: [
            IconButtonData(
              glyph: AppGlyphs.sort,
              tooltip: '切换排序',
              onPressed: () => setState(() => _sortByTemp = !_sortByTemp),
            ),
          ],
          items: [
            if (zones.isEmpty)
              const MioListItem(title: const Text('无匹配的温区'), subtitle: const Text('切换上方分类筛选查看其它温区')),
            for (final z in zones)
              MioListItem(
                leading: GlyphIcon(MioGlyphs.thermometer, color: tempColorOf(context, asDouble(z['tempC']))),
                title: Text('${z['name']}'),
                subtitle: Text('ID ${z['id'] ?? '—'} · 状态 ${z['state'] ?? '正常'} · 权限 ${z['priv'] ?? 'FREE'}'),
                trailing: Text(
                  '${fmtNum(asDouble(z['tempC']), 1)}°C',
                  style: AppTextStyle.body.of(context, emphasized: true).toTabular.copyWith(color: tempColorOf(context, asDouble(z['tempC']))),
                ),
                onTap: () => _showZoneSheet(context, z),
                contextMenuEnabled: true,
                contextMenuBuilder: (_) => [
                  PopupMenuItem(
                    label: '复制温区温度',
                    glyph: AppGlyphs.copy,
                    onPressed: () => copyMioText('${z['name']}: ${fmtNum(asDouble(z['tempC']), 2)}°C'),
                  ),
                ],
              ),
          ],
          last: true,
        ),

        generateSection(
          title: 'HAL 硬件抽象层温度 (${store.halTemps.length})',
          items: [
            if (store.halTemps.isEmpty)
              const MioListItem(title: const Text('HAL 温度列表为空'), subtitle: const Text('部分机型需 Shizuku / Root 才能读取热 HAL 节点')),
            for (final h in store.halTemps)
              MioListItem(
                title: Text('${h['name']}'),
                subtitle: Text('${h['typeLabel'] ?? h['type'] ?? ''}'),
                trailing: Text('${fmtNum(asDouble(h['tempC']), 1)}°C', style: AppTextStyle.body.of(context).toTabular),
              ),
          ],
          last: true,
        ),

        generateSection(
          title: '物理传感器',
          items: [
            MioListItem.open(
              leading: const GlyphIcon(AppGlyphs.radar),
              title: const Text('全量系统传感器实时数值'),
              subtitle: const Text('加速度、陀螺仪、地磁、光线、气压、接近度等'),
              builder: (_) => SensorsPage(store: store),
            ),
          ],
          last: true,
        ),
      ],
    );
  }

  void _showZoneSheet(BuildContext context, Map<String, dynamic> z) {
    showSnapSheet<void>(
      context,
      builder: (context, controller) {
        return AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            // Find updated zone by id/name
            final id = z['id']?.toString();
            Map<String, dynamic> cur = z;
            for (final item in widget.store.thermalAll) {
              if (item['id']?.toString() == id && item['name'] == z['name']) {
                cur = item;
                break;
              }
            }
            final t = asDouble(cur['tempC']);
            return MioPageScaffold(
              title: '温区详情',
              store: widget.store,
              children: [
                HeroMetricCard(
                  title: '${cur['name']}',
                  value: fmtNum(t, 2),
                  unit: '°C',
                  glyph: MioGlyphs.thermometer,
                  accent: tempColorOf(context, t),
                  caption: '当前实时采样值（自动刷新）',
                ),
                generateSection(
                  title: '温区属性',
                  items: [
                    MioListItem(title: const Text('温区编号'), trailing: Text('${cur['id'] ?? '—'}')),
                    MioListItem(title: const Text('温区名称'), trailing: Text('${cur['name']}')),
                    MioListItem(title: const Text('毫摄氏度原始值'), trailing: Text('${cur['tempMC'] ?? '—'}')),
                    MioListItem(title: const Text('安全阈值'), trailing: Text('${cur['tempSafe'] ?? '—'}°C')),
                    MioListItem(title: const Text('状态'), trailing: Text('${cur['state'] ?? '正常'}')),
                    MioListItem(title: const Text('读取权限级别'), trailing: Text('${cur['priv'] ?? 'FREE'}')),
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
