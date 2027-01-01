import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

class SensorsPage extends StatefulWidget {
  const SensorsPage({super.key, required this.store});

  final MioStore store;

  @override
  State<SensorsPage> createState() => _SensorsPageState();
}

class _SensorsPageState extends State<SensorsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.acquireSensors();
  }

  @override
  void dispose() {
    _searchController.dispose();
    widget.store.releaseSensors();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: widget.store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final query = _query.trim().toLowerCase();

    final all = store.sensorsList
        .where((s) {
          if (query.isEmpty) return true;
          final name = '${s['name'] ?? ''}'.toLowerCase();
          final vendor = '${s['vendor'] ?? ''}'.toLowerCase();
          final st = '${s['stringType'] ?? ''}'.toLowerCase();
          return name.contains(query) ||
              vendor.contains(query) ||
              st.contains(query);
        })
        .toList(growable: false);

    final groups = <String, List<Map<String, dynamic>>>{};
    for (final s in all) {
      final cat = _sensorCategory(
        asInt(s['type']) ?? -1,
        s['stringType']?.toString(),
      );
      groups.putIfAbsent(cat, () => <Map<String, dynamic>>[]).add(s);
    }

    final children = <Widget>[
      SectionCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '传感器',
                    style: AppTextStyle.headline.of(context, emphasized: true),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '已注册 ${store.sensorsList.length} 个 · ${store.liveSensors.length} 路实时数据${query.isEmpty ? '' : ' · 匹配 ${all.length} 个'}',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            mioArt('mio_sensor.png', size: 64, enabled: store.showArtwork),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const SizedBox(height: 12),
      SearchField(
        controller: _searchController,
        hintText: '搜索传感器名称、厂商或类型',
        onChanged: (v) => setState(() => _query = v),
      ),
    ];

    if (store.sensorsList.isEmpty) {
      children.addAll([
        const SizedBox(height: 12),
        SectionCard(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Text(
                  '正在读取系统传感器列表…',
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: store.refreshSensorsList,
                  child: const Text('重新加载'),
                ),
              ],
            ),
          ),
        ),
      ]);
    } else if (all.isEmpty) {
      children.addAll([
        const SizedBox(height: 12),
        SectionCard(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Text(
                '没有找到匹配“$_query”的传感器',
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ),
        ),
      ]);
    }

    final keys = groups.keys.toList(growable: false)..sort();
    for (final key in keys) {
      final list = groups[key]!;
      children.add(
        mioAnimatedSection(
          title: '$key (${list.length})',
          items: [
            for (final (i, s) in list.indexed) _buildSensorRow(context, s, i),
          ],
        ),
      );
    }

    return MioPageScaffold(
      title: '传感器',
      store: store,
      onRefresh: () async {
        await store.refreshSensorsList();
        await store.refresh(force: true);
      },
      actions: [
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: '重新枚举传感器',
          onPressed: store.refreshSensorsList,
        ),
      ],
      children: children,
    );
  }

  Widget _buildSensorRow(
    BuildContext context,
    Map<String, dynamic> s, [
    int index = 0,
  ]) {
    final type = asInt(s['type']) ?? -1;
    final values = _valuesOf(widget.store, s, type);
    final scheme = context.colorScheme;
    final valText = values.isEmpty
        ? '无实时值'
        : values
              .take(3)
              .map((v) => v.toStringAsFixed(v.abs() >= 100 ? 1 : 3))
              .join('  ');
    return MioListItem(
      key: ValueKey(
        'sensor_${s['stringType'] ?? type}_${s['name'] ?? ''}_$index',
      ),
      title: Text(
        '${s['name'] ?? 'Sensor #$type'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${_shortType(s['stringType'])} · ${s['vendor'] ?? '未知厂商'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 140),
        child: Text(
          valText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .toTabular
              .copyWith(color: scheme.onSurface),
        ),
      ),
      onTap: () => _showSensorDetail(context, s, type),
      contextMenuBuilder: (_) => [
        PopupMenuItem(
          label: '复制传感器信息',
          onPressed: () => copyMioText(
            '${s['name']} (${s['stringType']})\n厂商: ${s['vendor']}\n量程: ${s['maxRange']}, 分辨率: ${s['resolution']}, 功耗: ${s['power']} mA',
          ),
        ),
      ],
      contextMenuEnabled: true,
    );
  }

  void _showSensorDetail(
    BuildContext context,
    Map<String, dynamic> s,
    int type,
  ) {
    showSnapSheet<void>(
      context,
      builder: (context, controller) {
        return AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final vals = _valuesOf(widget.store, s, type);
            return MioPageScaffold(
              title: '传感器详情',
              store: widget.store,
              children: [
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${s['name'] ?? ''}',
                        style: AppTextStyle.title3.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (vals.isEmpty)
                        Text(
                          '当前未收到该传感器的实时回调',
                          style: AppTextStyle.footnote.of(context),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < vals.length; i++)
                              Text(
                                '轴 $i · ${vals[i].toStringAsFixed(4)}',
                                style: AppTextStyle.footnote
                                    .of(context)
                                    .toTabular,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                mioAnimatedSection(
                  title: '参数规格',
                  items: [
                    MioListItem(
                      title: const Text('类型编号 (type)'),
                      trailing: Text('$type'),
                    ),
                    MioListItem(
                      title: const Text('类型字符串'),
                      trailing: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 190),
                        child: Text(
                          '${s['stringType'] ?? '—'}',
                          maxLines: 2,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    MioListItem(
                      title: const Text('厂商 (vendor)'),
                      trailing: Text('${s['vendor'] ?? '—'}'),
                    ),
                    MioListItem(
                      title: const Text('驱动版本'),
                      trailing: Text('${s['version'] ?? '—'}'),
                    ),
                    MioListItem(
                      title: const Text('最大量程'),
                      trailing: Text(fmtNum(asDouble(s['maxRange']), 2)),
                    ),
                    MioListItem(
                      title: const Text('分辨率'),
                      trailing: Text('${s['resolution'] ?? '—'}'),
                    ),
                    MioListItem(
                      title: const Text('功耗'),
                      trailing: Text('${s['power'] ?? '—'} mA'),
                    ),
                    MioListItem(
                      title: const Text('最小报告延迟'),
                      trailing: Text('${s['minDelay'] ?? '—'} µs'),
                    ),
                    MioListItem(
                      title: const Text('唤醒传感器'),
                      trailing: Text(asBool(s['wakeUp']) ? '是' : '否'),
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

  static List<double> _valuesOf(
    MioStore store,
    Map<String, dynamic> s,
    int type,
  ) {
    final live = store.liveSensors[type.toString()];
    final liveList = asList(
      live,
    ).map((e) => asDouble(e)).whereType<double>().toList(growable: false);
    if (liveList.isNotEmpty) return liveList;
    return asList(
      s['values'],
    ).map((e) => asDouble(e)).whereType<double>().toList(growable: false);
  }

  static String _shortType(String? st) {
    if (st == null || st.isEmpty) return '未知类型';
    return st.replaceFirst('android.sensor.', '');
  }

  static String _sensorCategory(int type, String? stringType) {
    switch (type) {
      case 1:
      case 4:
      case 10:
      case 11:
      case 15:
      case 16:
      case 20:
      case 35:
        return '运动与加速度';
      case 2:
      case 3:
      case 9:
      case 17:
        return '方位与磁场';

      case 5:
      case 6:
      case 7:
      case 8:
      case 12:
      case 13:
      case 14:
      case 18:
      case 19:
        return '环境与接近';
      default:
        if (stringType != null && stringType.contains('gyro')) return '运动与加速度';
        return '其他与厂商自定义';
    }
  }
}
