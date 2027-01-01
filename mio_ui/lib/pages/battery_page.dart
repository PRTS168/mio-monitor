import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_widgets.dart';

/// 电池页（分支 BatteryScreen 布局）：
/// 1. 功率 Hero 卡（电量 GaugeRing 圆环 + 充电状态 Chip + 功率大数字 + 充电器输入/电池电压电流与续航估算）
/// 2. 充电器协商（negV · negA · ~xx W 上限）
/// 3. 功率曲线（近 60s · V×I 实时）
/// 4. 电压 / 电流 双曲线
/// 5. 温度曲线（当前 xx.x °C）
/// 6. 电池详情（健康、设计/满电容量、健康度、循环、充电类型、OCV、充电截止电压、累计充入电量 + 口径说明）
/// 7. 电池温度（内核 vs 系统广播 双列指标）
/// 8. 容量趋势 · 24h（本地 60s 粒度记录）
class BatteryPage extends StatelessWidget {
  const BatteryPage({super.key, required this.store});

  final MioStore store;

  /// Reference-branch estimate: uses the learned full-charge capacity
  /// (`chargeFull`, falling back to `chargeDesign`) instead of a hard-coded
  /// 5000 mAh pack, charging remaining time from adapter input power and
  /// discharging runtime from the discharge current.
  String? _estimateText(
    Map<String, dynamic> b,
    double soc,
    double fullMah,
    bool isCharging,
    bool isFull,
  ) {
    if (fullMah <= 0) return null;
    double? hours;
    if (isCharging && !isFull) {
      final inW = asDouble(b['effectiveInputPowerW']) ?? asDouble(b['inputPowerW']);
      final vmax = asDouble(b['voltageMaxV']) ?? 4.4;
      if (inW != null && inW > 0.5) {
        hours = ((100 - soc) / 100.0) * fullMah * vmax / 1000.0 / inW;
      }
    } else if (!isCharging) {
      final curD = (asDouble(b['currentDisplay']) ?? asDouble(b['currentA']) ?? 0).abs();
      if (curD > 0.02) hours = (soc / 100.0) * fullMah / (curD * 1000.0);
    }
    if (hours == null || !hours.isFinite || hours <= 0 || hours > 99) return null;
    final totalMin = (hours * 60).round();
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    final dur = h > 0 ? '${h}h ${m}min' : '${m}min';
    return isCharging ? '预计充满还剩 $dur（按当前功率估算）' : '预计续航约 $dur（按当前功率估算）';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final b = store.battery;
    final soc = (asDouble(b['capacity']) ?? 0).clamp(0, 100).toDouble();
    final volt = asDouble(b['voltage']) ?? 0;
    final cur = asDouble(b['currentA']) ?? 0;
    // Kernel battery status is the single source of truth (same as branch).
    final isCharging = b['isCharging'] == true;
    final isFull = b['isFull'] == true;
    final isPlugged = b['isPlugged'] == true;
    final pw = (asDouble(b['uiPowerW']) ?? asDouble(b['powerW']) ?? 0).abs();
    final chargingLike = isCharging && !isFull;
    final chargeMode = b['chargeMode']?.toString() ?? '';
    final fastCharge = chargeMode.contains('快充') ||
        chargeMode.contains('PPS') ||
        chargeMode.contains('PD') ||
        chargeMode.contains('VOOC') ||
        chargeMode.contains('Hyper') ||
        pw >= 18;

    final String stateLabel = isFull
        ? '已充满'
        : (isCharging
            ? (soc >= 100
                ? (cur.abs() >= 0.5 ? '满电收尾中' : '涓流补电中')
                : (fastCharge ? '快充中' : '充电中'))
            : (isPlugged ? '供电中' : '放电中'));

    // Charger negotiated voltage/current (uV / uA fallback V / A)
    final negUv = asDouble(b['maxChargingVoltageUv']) ?? asDouble(b['inputVoltUv']);
    final negUa = asDouble(b['maxChargingCurrentUa']) ?? asDouble(b['inputCurUa']);
    final negV = (negUv != null && negUv > 0) ? negUv / 1e6 : asDouble(b['inputVoltV']);
    final negA = (negUa != null && negUa > 0) ? negUa / 1e6 : asDouble(b['inputCurA']);
    final negW = (negV != null && negA != null) ? negV * negA : null;

    final tempC = asDouble(b['tempC']);
    final tempBm = asDouble(b['tempBmC']);
    final healthPct = asDouble(b['healthPercent']);
    final cfMah = asDouble(b['chargeFullUah']) != null ? asDouble(b['chargeFullUah'])! / 1000 : asDouble(b['chargeFull']);
    final cdMah = asDouble(b['chargeDesignUah']) != null ? asDouble(b['chargeDesignUah'])! / 1000 : asDouble(b['chargeDesign']);
    final ccMah = asDouble(b['chargeCounterUah']) != null ? asDouble(b['chargeCounterUah'])! / 1000 : null;
    final estText = _estimateText(b, soc, cfMah ?? cdMah ?? 0, isCharging, isFull);

    final pHist = store.histDoubles('power');
    final vHist = store.histDoubles('volt');
    final cHist = [for (final v in store.histDoubles('cur')) v.abs()];
    final tHist = store.histDoubles('temp');
    final cap24Raw = asList(store.frame['cap24']);
    final cap24 = [for (final e in cap24Raw) asDouble(asMap(e)['cap']) ?? 0.0];

    return MioPageScaffold(
      title: '电池',
      store: store,
      useShellTopBar: true,
      children: [
        PageTitleHeader(
          title: '电池',
          subtitle: '容量 · 电压电流 · 健康与循环',
          artAsset: 'mio_battery.png',
          showArtwork: store.showArtwork,
        ),

        // ① 功率 Hero
        SectionCard(
          title: '电池功率',
          subtitle: chargingLike ? '电池输入功率' : '电池输出功率',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GaugeRing(
                    fraction: soc / 100,
                    centerText: soc.toStringAsFixed(0),
                    unit: '电量 %',
                    color: soc < 20 ? const Color(0xFFE5484D) : scheme.primary,
                    size: 96,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TagBadge(label: stateLabel, color: chargingLike ? scheme.primary : scheme.onSurfaceVariant),
                        const SizedBox(height: 6),
                        Text(
                          '${pw.toStringAsFixed(2)} W',
                          style: AppTextStyle.display.of(context, emphasized: true)
                              .toTabular
                              .copyWith(color: chargingLike ? scheme.primary : mioTempColor(context, tempC)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '电池 ${volt.toStringAsFixed(2)} V · ${cur.abs().toStringAsFixed(2)} A',
                          style: AppTextStyle.caption1.of(context).toTabular.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (chargingLike)
                Text(
                  '${chargeMode.isNotEmpty ? chargeMode : '充电器输入'} · ${(asDouble(b['inputVoltV']) ?? 0).toStringAsFixed(1)} V × ${(asDouble(b['inputCurA']) ?? 0).toStringAsFixed(2)} A',
                  style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant),
                ),
              if (estText != null)
                Padding(
                  padding: EdgeInsets.only(top: chargingLike ? 3 : 0),
                  child: Text(
                    estText,
                    style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant),
                  ),
                )
              else if (!chargingLike)
                Text(
                  isCharging ? '已充满 · 无需估算续航' : '当前电流过低，暂不估算续航',
                  style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),

        // ② 充电器协商
        if (negV != null || negA != null)
          SectionCard(
            title: '充电器协商',
            subtitle: '系统上报 · 免提权',
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(negV?.toStringAsFixed(1) ?? '—',
                    style: AppTextStyle.title1.of(context, emphasized: true).toTabular),
                const SizedBox(width: 3),
                Text('V', style: AppTextStyle.subheadline.of(context).copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(width: 14),
                Text(negA?.toStringAsFixed(2) ?? '—',
                    style: AppTextStyle.title1.of(context, emphasized: true).toTabular),
                const SizedBox(width: 3),
                Text('A', style: AppTextStyle.subheadline.of(context).copyWith(color: scheme.onSurfaceVariant)),
                const Spacer(),
                if (negW != null)
                  Text('上限 ~${negW.toStringAsFixed(0)} W',
                      style: AppTextStyle.caption1.of(context).toTabular.copyWith(color: scheme.primary)),
              ],
            ),
          ),

        // ③ 功率曲线
        SectionCard(
          title: '功率曲线',
          subtitle: '近 60s · V×I 实时',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mioSparkline(values: pHist, color: scheme.primary, minScale: 100, capacity: 120, revision: store.frameTick),
              const SizedBox(height: 8),
              Text('当前 ${pw.toStringAsFixed(2)} W',
                  style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),

        // ④ 电压 / 电流
        SectionCard(
          title: '电压 / 电流',
          subtitle: '近 60s · 同源实时',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('电压 ${volt.toStringAsFixed(2)} V',
                  style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(color: scheme.primary)),
              const SizedBox(height: 4),
              mioSparkline(values: vHist, color: scheme.primary, minScale: 4.6, capacity: 120, revision: store.frameTick),
              const SizedBox(height: 12),
              Text('电流 ${cur.abs().toStringAsFixed(2)} A',
                  style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(color: const Color(0xFF14B8A6))),
              const SizedBox(height: 4),
              mioSparkline(values: cHist, color: const Color(0xFF14B8A6), minScale: 5, capacity: 120, revision: store.frameTick),
            ],
          ),
        ),

        // ⑤ 温度曲线
        SectionCard(
          title: '温度曲线',
          subtitle: '内核上报',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mioSparkline(values: tHist, color: mioTempColor(context, tempC), minScale: 60, capacity: 120, revision: store.frameTick),
              const SizedBox(height: 8),
              Text('当前 ${tempC?.toStringAsFixed(1) ?? '—'} °C',
                  style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),

        // ⑥ 电池详情
        SectionCard(
          title: '电池详情',
          child: Column(
            children: [
              InfoRow(label: '健康状态', value: b['health']?.toString() ?? '—'),
              InfoRow(label: '设计容量', value: cdMah != null ? cdMah.toStringAsFixed(0) : '—', unit: 'mAh'),
              InfoRow(label: '满电学习容量', value: cfMah != null ? cfMah.toStringAsFixed(0) : '—', unit: 'mAh'),
              InfoRow(label: '健康度', value: healthPct != null ? healthPct.toStringAsFixed(1) : '—', unit: '%'),
              InfoRow(label: '循环次数', value: asInt(b['cycleCount']) != null ? '${asInt(b['cycleCount'])}' : '—', unit: '次'),
              InfoRow(label: '充电类型', value: b['chargeType']?.toString() ?? b['chargeMode']?.toString() ?? '—'),
              InfoRow(label: '电池技术', value: b['tech']?.toString() ?? '—'),
              InfoRow(label: '开路电压 OCV', value: asDouble(b['voltageOcvV'])?.toStringAsFixed(3) ?? '—', unit: 'V'),
              InfoRow(label: '充电截止电压', value: asDouble(b['voltageMaxV'])?.toStringAsFixed(2) ?? '—', unit: 'V'),
              InfoRow(label: '当前电荷量', value: ccMah != null ? ccMah.toStringAsFixed(0) : '—', unit: 'mAh'),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '容量与健康度取自电量计 sys/battery uevent 与电池广播双口径，学习容量随充放电校准更新',
                  style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),

        // ⑦ 电池温度双列
        SectionCard(
          title: '电池温度',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: MetricCell(
                      label: '内核',
                      value: tempC?.toStringAsFixed(1) ?? '—',
                      unit: '°C',
                      color: mioTempColor(context, tempC),
                      valueFontSize: 26,
                    ),
                  ),
                  Expanded(
                    child: MetricCell(
                      label: '系统广播',
                      value: tempBm?.toStringAsFixed(1) ?? '—',
                      unit: '°C',
                      color: mioTempColor(context, tempBm),
                      valueFontSize: 26,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('两处采样点不同，属正常小差异（1–3°C）',
                    style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant)),
              ),
            ],
          ),
        ),

        // ⑧ 24h 容量趋势
        SectionCard(
          title: '容量趋势 · 24h',
          subtitle: '本地记录 · 60s 粒度',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cap24.length >= 2)
                mioSparkline(values: cap24, color: scheme.primary, minScale: 100, capacity: 120, revision: store.frameTick)
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text('正在积累历史容量记录，约 1–2 小时后显示曲线',
                      style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant)),
                ),
              const SizedBox(height: 8),
              Text('当前电量 ${soc.toStringAsFixed(0)}% · 共记录 ${cap24.length} 个时间点',
                  style: AppTextStyle.caption2.of(context).copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}
