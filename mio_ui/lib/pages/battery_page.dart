import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';

class BatteryPage extends StatefulWidget {
  const BatteryPage({super.key, required this.store});

  final MioStore store;

  @override
  State<BatteryPage> createState() => _BatteryPageState();
}

class _BatteryPageState extends State<BatteryPage> {
  String _metric = 'power';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final b = store.battery;

    final soc = asDouble(b['capacity']);
    final voltage = asDouble(b['voltage']);
    final current = asDouble(b['currentA']) ?? _uAtoA(b['currentNowUa']);
    final powerW = asDouble(b['powerShown']) ?? asDouble(b['uiPowerW']) ?? asDouble(b['powerW']);
    final temp = asDouble(b['tempC']) ?? asDouble(b['tempBmC']);
    final healthPct = asDouble(b['healthPercent']);
    final cycle = b['cycleCount'];
    final fullUah = asDouble(b['chargeFull']) ?? _uAtoUah(b['chargeFullUah']);
    final designUah = asDouble(b['chargeDesign']) ?? _uAtoUah(b['chargeDesignUah']);
    final ccUah = _uAtoUah(b['chargeCounterUah']);
    final isCharging = asBool(b['isCharging']) || (powerW != null && powerW > 0.3);
    final isPlugged = asBool(b['isPlugged']) || isCharging;
    final accent = isCharging ? scheme.primary : batteryColorOf(context, soc);

    final inputVolt = asDouble(b['inputVoltV']);
    final inputCur = asDouble(b['inputCurA']);
    final inputPower = asDouble(b['inputPowerW']) ?? (inputVolt != null && inputCur != null ? inputVolt * inputCur : null);

    return MioPageScaffold(
      title: '电池与供电',
      store: store,
      onRefresh: () => store.refresh(force: true),
      actions: [
        IconButtonData(
          glyph: AppGlyphs.export,
          tooltip: '导出 CSV 报告',
          onPressed: () async {
            final msg = await store.exportCsv();
            showMioBanner(msg, level: bannerLevelFromMessage(msg));
          },
        ),
      ],
      children: [
        // Battery hero card
        SectionCard(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            statusPill(context, '${b['status'] ?? '未知状态'}', accent),
                            if (isPlugged) statusPill(context, '已接入电源', scheme.primary),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              soc != null ? soc.toStringAsFixed(0) : '—',
                              style: AppTextStyle.display.of(context, emphasized: true).toTabular.copyWith(color: scheme.onSurface),
                            ),
                            Text(' %', style: AppTextStyle.title2.of(context, emphasized: true).copyWith(color: scheme.onSurfaceVariant)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      mioArt('mio_battery.png', size: 86, enabled: store.showArtwork),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: soc != null ? (soc / 100).clamp(0.0, 1.0) : null,
                minHeight: 8,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '功率 ${powerW != null ? powerW.toStringAsFixed(2) : '—'} W · ${fmtNum(temp, 1)}°C',
                      style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  statusPill(context, '${b['chargeMode'] ?? b['chargeType'] ?? '标准供电'}', scheme.secondary),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        SegmentedControl<String>(
          segments: const [
            ('power', '功率 W'),
            ('cur', '电流 A'),
            ('volt', '电压 V'),
            ('temp', '温度 °C'),
          ],
          value: _metric,
          onChanged: (v) => setState(() => _metric = v),
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _buildChart(context, _metric, b),
        ),
        const SizedBox(height: 12),

        miniRow(
          MiniStatCard(
            label: '端电压',
            value: fmtNum(voltage, 3),
            unit: 'V',
            glyph: AppGlyphs.bolt,
            accent: scheme.primary,
            caption: 'OCV ${fmtNum(asDouble(b['voltageOcvV']), 3)} V',
          ),
          MiniStatCard(
            label: '电池电流',
            value: fmtNum(current, 3),
            unit: 'A',
            glyph: AppGlyphs.speed,
            accent: scheme.secondary,
            caption: isCharging ? '正向充入' : '负向放电',
          ),
        ),
        const SizedBox(height: 10),
        miniRow(
          MiniStatCard(
            label: '电池温度',
            value: fmtNum(temp, 1),
            unit: '°C',
            glyph: MioGlyphs.thermometer,
            accent: tempColorOf(context, temp),
            caption: 'BM 温度 ${fmtNum(asDouble(b['tempBmC']), 1)}°C',
          ),
          MiniStatCard(
            label: '健康度',
            value: fmtNum(healthPct, 0),
            unit: '%',
            glyph: MioGlyphs.health,
            accent: scheme.tertiary,
            caption: '${b['health'] ?? 'GOOD'} · 循环 $cycle',
          ),
        ),

        generateSection(
          title: '容量与健康详情',
          items: [
            MioListItem(title: const Text('当前电量'), trailing: Text('${soc?.toStringAsFixed(0) ?? '—'}%')),
            MioListItem(title: const Text('电池技术'), trailing: Text('${b['tech'] ?? 'Li-ion'}')),
            MioListItem(
              title: const Text('满充容量 / 设计容量'),
              trailing: Text('${fullUah != null ? (fullUah / 1000).toStringAsFixed(0) : '—'} / ${designUah != null ? (designUah / 1000).toStringAsFixed(0) : '—'} mAh'),
            ),
            MioListItem(title: const Text('剩余电荷 (Charge Counter)'), trailing: Text('${ccUah != null ? (ccUah / 1000).toStringAsFixed(0) : '—'} mAh')),
            MioListItem(title: const Text('循环次数'), trailing: Text('${cycle ?? '—'}')),
            MioListItem(title: const Text('原始功耗计算 (powerCalcW)'), trailing: Text('${fmtNum(asDouble(b['powerCalcW']), 2)} W')),
          ],
        ),

        generateSection(
          title: '充电器输入侧对照',
          footer: '输入侧为充电器协议输出（如 PD / PPS），电池侧为电芯实际受电，两者差值包含降压转换损耗。',
          items: [
            MioListItem(title: const Text('输入电压'), trailing: Text('${fmtNum(inputVolt, 3)} V')),
            MioListItem(title: const Text('输入电流'), trailing: Text('${fmtNum(inputCur, 3)} A')),
            MioListItem(
              title: const Text('输入功率'),
              subtitle: const Text('协议输入功率（未扣转换损耗）'),
              trailing: Text('${fmtNum(inputPower, 2)} W', style: AppTextStyle.body.of(context, emphasized: true).toTabular.copyWith(color: scheme.primary)),
            ),
            MioListItem(title: const Text('有效输入功率'), trailing: Text('${fmtNum(asDouble(b['effectiveInputPowerW']), 2)} W')),
            MioListItem(title: const Text('电压微伏值 (voltageNowUv)'), trailing: Text('${b['voltageNowUv'] ?? '—'}')),
            MioListItem(title: const Text('最大充电电流'), trailing: Text(_uaText(b['maxChargingCurrentUa']))),
            MioListItem(title: const Text('最大充电电压'), trailing: Text(_uvText(b['maxChargingVoltageUv']))),
            MioListItem(title: const Text('充电限流阈值'), trailing: Text('${b['chargeControlLimit'] ?? '—'} / ${b['chargeControlLimitMax'] ?? '—'}')),
            MioListItem(title: const Text('数据源'), trailing: Text(asBool(b['ueventUsed']) ? 'uevent 原始接口' : 'BatteryManager / 节点')),
          ],
          last: true,
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 0),
          child: Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    final msg = await store.exportCsv();
                    showMioBanner(msg, level: bannerLevelFromMessage(msg));
                  },
                  child: const Text('导出完整 CSV 监测报告'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final msg = await store.oneClickAuth();
                    showMioBanner(msg, level: bannerLevelFromMessage(msg));
                  },
                  child: const Text('提权解锁更多字段'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChart(BuildContext context, String metric, Map<String, dynamic> b) {
    final scheme = context.colorScheme;
    switch (metric) {
      case 'cur':
        final cur = asDouble(b['currentA']) ?? 0;
        return ChartCard(
          key: const ValueKey<String>('chart_cur'),
          title: '电池电流历史',
          values: widget.store.histDoubles('cur'),
          capacity: 60,
          minScale: 2,
          color: scheme.secondary,
          revision: widget.store.frameTick,
          valueText: '${fmtNum(cur, 3)} A',
          subtitle: '单位：安培 (A)',
        );
      case 'volt':
        final v = asDouble(b['voltage']) ?? 0;
        return ChartCard(
          key: const ValueKey<String>('chart_volt'),
          title: '电池端电压历史',
          values: widget.store.histDoubles('volt'),
          capacity: 60,
          minScale: 4.4,
          color: scheme.tertiary,
          revision: widget.store.frameTick,
          valueText: '${fmtNum(v, 3)} V',
        );
      case 'temp':
        final t = asDouble(b['tempC']) ?? 0;
        return ChartCard(
          key: const ValueKey<String>('chart_temp'),
          title: '电池温度历史',
          values: widget.store.histDoubles('temp'),
          capacity: 60,
          minScale: 45,
          color: tempColorOf(context, t),
          revision: widget.store.frameTick,
          valueText: '${fmtNum(t, 1)} °C',
        );
      default:
        final pw = asDouble(b['powerShown']) ?? asDouble(b['powerW']) ?? 0;
        return ChartCard(
          key: const ValueKey<String>('chart_power'),
          title: '充放电功率历史',
          values: widget.store.histDoubles('power'),
          capacity: 60,
          minScale: 20,
          color: scheme.primary,
          revision: widget.store.frameTick,
          valueText: '${pw.toStringAsFixed(2)} W',
        );
    }
  }

  static double? _uAtoA(dynamic raw) {
    final v = asDouble(raw);
    if (v == null || v == 0) return null;
    return v / 1000000.0;
  }

  static double? _uAtoUah(dynamic raw) {
    final v = asDouble(raw);
    if (v == null || v == 0) return null;
    return v / 1000.0;
  }

  static String _uaText(dynamic raw) {
    final v = asDouble(raw);
    if (v == null || v == 0) return '—';
    return '${(v / 1000000).toStringAsFixed(2)} A';
  }

  static String _uvText(dynamic raw) {
    final v = asDouble(raw);
    if (v == null || v == 0) return '—';
    return '${(v / 1000000).toStringAsFixed(2)} V';
  }
}
