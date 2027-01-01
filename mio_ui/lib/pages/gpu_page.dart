import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_widgets.dart';

/// GPU 独立专页（分支 GpuScreen 布局）：
/// 1. 占用 Hero 卡（MHz / °C Chip + 频率来源 + 0–100% 占用曲线）
/// 2. 核心温度卡（GPU 核心 0 / 1）
/// 3. 温度曲线卡
class GpuPage extends StatelessWidget {
  const GpuPage({super.key, required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final gpu = store.gpu ?? const <String, dynamic>{};
    final busy = asDouble(gpu['busyPercent']);
    final mhz = asDouble(gpu['freqMHz'])?.toInt();
    final t0 = asDouble(gpu['temp0C']);
    final t1 = asDouble(gpu['temp1C']);
    final freqNode = gpu['freqNode']?.toString() ?? '';
    final busyHist = store.histDoubles('gpuBusy');
    final tempHist = store.histDoubles('gpuTemp');

    final freqNote = mhz != null
        ? (freqNode.isNotEmpty ? 'kgsl gpuclk · $freqNode' : 'kgsl gpuclk · 内核上报')
        : '需 Root / Shizuku · 授权后读取频率节点';

    return MioPageScaffold(
      title: 'GPU',
      store: store,
      useShellTopBar: true,
      children: [
        PageTitleHeader(
          title: 'GPU',
          subtitle: '占用 · 频率 · 核心温度',
          artAsset: 'mio_gpu.png',
          showArtwork: store.showArtwork,
        ),
        SectionCard(
          title: 'GPU 占用',
          subtitle: '使用率 · 内核上报',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    busy == null ? '—' : busy.toStringAsFixed(0),
                    style: AppTextStyle.display.of(context, emphasized: true).toTabular.copyWith(color: scheme.primary),
                  ),
                  const SizedBox(width: 4),
                  Text('%', style: AppTextStyle.headline.of(context).copyWith(color: scheme.onSurfaceVariant)),
                  const Spacer(),
                  if (mhz != null) ...[
                    TagBadge(label: '$mhz MHz', color: scheme.primary),
                    const SizedBox(width: 6),
                  ],
                  if (t0 != null) TagBadge(label: '${t0.toStringAsFixed(1)} °C', color: mioTempColor(context, t0)),
                ],
              ),
              const SizedBox(height: 8),
              Text(freqNote, style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              mioSparkline(values: busyHist, color: scheme.primary, minScale: 100, capacity: 60, revision: store.frameTick),
            ],
          ),
        ),
        SectionCard(
          title: '核心温度',
          subtitle: 'GPU 温区 · 核心',
          child: Column(
            children: [
              InfoRow(label: 'GPU 核心 0', value: t0?.toStringAsFixed(1) ?? '—', unit: '°C', color: mioTempColor(context, t0)),
              InfoRow(label: 'GPU 核心 1', value: t1?.toStringAsFixed(1) ?? '—', unit: '°C', color: mioTempColor(context, t1)),
            ],
          ),
        ),
        SectionCard(
          title: '温度曲线',
          subtitle: 'GPU 核心 0 · 近 60s',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mioSparkline(values: tempHist, color: mioTempColor(context, t0), minScale: 80, capacity: 120, revision: store.frameTick),
              const SizedBox(height: 8),
              Text('当前 ${t0?.toStringAsFixed(1) ?? '—'} °C',
                  style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}
