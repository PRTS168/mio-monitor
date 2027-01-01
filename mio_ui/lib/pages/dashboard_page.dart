import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph_icon.dart';

import '../bridge/mio_bridge.dart';
import '../shell/mio_shell.dart';
import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_widgets.dart';

/// 仪表盘（分支 DashboardScreen 布局结构，视觉全部来自原版 prism_ui）：
/// 1. 2x2 总览（电量 / CPU 占用 / 内存已用 / 最高结温或电池温度）
/// 2. CPU 占用曲线（0–100% 固定量程）
/// 3. 电池概览迷你横卡（点击切到电池 Tab）
/// 4. GPU 占用 | 负载 双卡并排
/// 5. 内存详情（已用条 + Swap 条 + 缓存/Swap 明细）
class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.store,
    required this.onSwitchTab,
    required this.onOpenSettings,
  });

  final MioStore store;
  final MioSwitchTab onSwitchTab;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final scheme = context.colorScheme;
    final f = store.frame;
    final b = store.battery;
    final m = store.mem ?? const <String, dynamic>{};
    final auth =
        store.shizukuAuthorized || store.shizukuActive || store.rootAvailable;

    final soc = asInt(b['capacity']) ?? asInt(b['soc']);
    // Kernel `status == Charging` is the single source of truth (same as the
    // reference branch). Negative current / negative power means discharging,
    // so the old sign heuristics mislabelled every unplugged phone as charging.
    final isCharging = b['isCharging'] == true;
    final isFull = b['isFull'] == true;
    final isPlugged = b['isPlugged'] == true;
    final pwRaw = asDouble(b['uiPowerW']);
    final pAbs = pwRaw?.abs();
    final volt =
        asDouble(b['voltage']) ??
        (asDouble(b['voltageNowUv']) == null
            ? null
            : asDouble(b['voltageNowUv'])! / 1e6);
    final curAbs =
        (asDouble(b['currentA']) ??
                (asDouble(b['currentNowUa']) == null
                    ? null
                    : asDouble(b['currentNowUa'])! / 1e6))
            ?.abs();
    final chargingLike = isCharging && !isFull;

    final String batStatus = b['isCharging'] is! bool
        ? '状态未知'
        : isFull
        ? '已充满'
        : (isCharging
              ? ((pAbs ?? 0) >= 18 ? '快充中' : '充电中')
              : (isPlugged ? '供电中' : '放电中'));
    final sign = pAbs == null
        ? ''
        : (chargingLike ? '+' : (pAbs < 0.05 ? '' : '−'));
    final pwText = '$sign${fmtNum(pAbs, 1)} W';

    final maxTemp = store.maxThermalC;
    final batTemp = asDouble(b['tempC']);
    final tempVal = maxTemp ?? batTemp;

    final usedPct = asDouble(m['usedPercent']);
    final swapPct = asDouble(m['swapUsedPercent']);
    double? kbToGb(dynamic raw) {
      final value = asDouble(raw);
      return value == null ? null : value / (1024 * 1024);
    }

    final totalGb = asDouble(m['totalGB']) ?? kbToGb(m['totalKB']);
    final availGb = asDouble(m['availGB']) ?? kbToGb(m['availKB']);
    final cachedGb = kbToGb(m['cachedKB']);
    final swapUsedGb = asDouble(m['swapUsedGB']);
    final swapTotalGb = asDouble(m['swapTotalGB']) ?? kbToGb(m['swapTotalKB']);

    final loadRaw = f['loadStr']?.toString() ?? '';
    final loadParts = loadRaw.trim().isEmpty
        ? <String>[]
        : loadRaw.trim().split(RegExp(r'\s+'));
    final load1 = loadParts.isNotEmpty ? loadParts[0] : '—';
    final loadAll = loadParts.length >= 3
        ? '${loadParts[0]} · ${loadParts[1]} · ${loadParts[2]}'
        : loadRaw;

    final cpuTotal = asDouble(f['cpuTotalPercent']);
    final cpuHist = store.histDoubles('cpuTotal');
    final gpuBusy = asDouble(store.gpu?['busyPercent']);

    return MioPageScaffold(
      title: '仪表盘',
      store: store,
      useShellTopBar: true,
      onRefresh: () => store.refresh(force: true),
      children: [
        // ① 总览 2x2
        SectionCard(
          title: '总览',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: MetricCell(
                      label: '电量',
                      value: soc == null ? '—' : '$soc',
                      unit: '%',
                      sub: batStatus,
                      color: scheme.onSurface,
                    ),
                  ),
                  Expanded(
                    child: MetricCell(
                      label: 'CPU 占用',
                      value: cpuTotal == null
                          ? '—'
                          : cpuTotal.toStringAsFixed(0),
                      unit: '%',
                      sub: auth ? 'proc/stat 差分' : '授权后解锁',
                      color: cpuTotal != null && cpuTotal >= 80
                          ? const Color(0xFFE5484D)
                          : scheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: MetricCell(
                      label: '内存已用',
                      value: usedPct == null ? '—' : usedPct.toStringAsFixed(0),
                      unit: '%',
                      sub: totalGb != null && availGb != null && totalGb > 0
                          ? '${(totalGb - availGb).toStringAsFixed(1)} / ${fmtNum(totalGb, 1)} GB'
                          : 'meminfo',
                    ),
                  ),
                  Expanded(
                    child: MetricCell(
                      label: maxTemp != null ? '最高结温' : '电池温度',
                      value: tempVal == null ? '—' : tempVal.toStringAsFixed(1),
                      unit: '°C',
                      sub: maxTemp != null ? store.maxThermalName : '电池温度',
                      color: mioTempColor(context, tempVal),
                    ),
                  ),
                ],
              ),
              if (!auth) ...[
                const SizedBox(height: 12),
                PressSurface(
                  fill: scheme.onSurface.opacity10,
                  shape: AppShape.all(10),
                  onPressed: onOpenSettings,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '前往设置授权，读取完整 CPU 数据',
                            style: AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: scheme.onSurface),
                          ),
                        ),
                        GlyphIcon(
                          AppGlyphs.chevronForward,
                          size: 13,
                          color: scheme.onSurface,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // ② CPU 占用曲线
        SectionCard(
          title: 'CPU 占用',
          subtitle: auth ? '近 60s · proc/stat' : '需授权解锁总占用曲线',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    cpuTotal == null ? '—' : cpuTotal.toStringAsFixed(1),
                    style: AppTextStyle.title1
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '%',
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const Spacer(),
                  Text(
                    '量程 0–100%',
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 8),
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

        // ③ 电池概览迷你横卡
        SectionCard(
          onPressed: () => onSwitchTab(MioTab.battery),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      batStatus,
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '电池概览',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    pwText,
                    style: AppTextStyle.title3
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${fmtNum(volt, 1)} V · ${fmtNum(curAbs, 2)} A',
                    style: AppTextStyle.caption1
                        .of(context)
                        .toTabular
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              GlyphIcon(
                AppGlyphs.chevronForward,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),

        // ④ GPU 占用 | 负载 双卡并排
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SectionCard(
                title: 'GPU 占用',
                onPressed: () => onSwitchTab(MioTab.gpu),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          gpuBusy == null ? '—' : gpuBusy.toStringAsFixed(0),
                          style: AppTextStyle.title1
                              .of(context, emphasized: true)
                              .toTabular
                              .copyWith(color: scheme.onSurface),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '%',
                          style: AppTextStyle.subheadline
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '使用率 · 内核上报',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SectionCard(
                title: '负载',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      load1,
                      style: AppTextStyle.title1
                          .of(context, emphasized: true)
                          .toTabular
                          .copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      loadAll.isEmpty ? '负载均值' : loadAll,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption2
                          .of(context)
                          .toTabular
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // ⑤ 内存详情
        SectionCard(
          title: '内存',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${fmtNum(availGb, 1)} GB',
                    style: AppTextStyle.title2
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '可用 / 共 ${fmtNum(totalGb, 1)} GB',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              BarRow(
                name: '内存已用',
                frac: (usedPct ?? 0) / 100,
                value: '${usedPct?.toStringAsFixed(0) ?? '—'}%',
                color: scheme.onSurface,
                nameWidth: 62,
              ),
              BarRow(
                name: 'Swap',
                frac: (swapPct ?? 0) / 100,
                value: '${swapPct?.toStringAsFixed(0) ?? '—'}%',
                color: scheme.onSurfaceVariant,
                nameWidth: 62,
              ),
              const SizedBox(height: 6),
              Text(
                '缓存 ${fmtNum(cachedGb, 1)} GB · Swap ${fmtNum(swapUsedGb, 2)} / ${fmtNum(swapTotalGb, 1)} GB',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
