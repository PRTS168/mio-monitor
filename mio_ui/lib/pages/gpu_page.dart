import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/mio_widgets.dart';

/// GPU 独立专页（分支 GpuScreen 布局）：
/// 1. 占用卡（MHz 频率、来源与 0–100% 占用曲线）
/// 2. 核心温度卡（GPU 核心 0 / 1）
/// 3. 温度曲线卡
class GpuPage extends StatelessWidget {
  const GpuPage({super.key, required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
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
        ? (freqNode.isNotEmpty ? freqNode : '内核上报')
        : '授权后可读取 GPU 频率';

    return MioPageScaffold(
      title: 'GPU',
      store: store,
      useShellTopBar: true,
      onRefresh: () => store.refresh(force: true),
      children: [
        SectionCard(
          title: 'GPU 占用',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    busy == null ? '—' : busy.toStringAsFixed(0),
                    style: AppTextStyle.display
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '%',
                    style: AppTextStyle.headline
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const Spacer(),
                  if (mhz != null) ...[
                    Text(
                      '$mhz MHz',
                      style: AppTextStyle.footnote
                          .of(context)
                          .toTabular
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                freqNote,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              mioSparkline(
                values: busyHist,
                color: scheme.onSurface,
                minScale: 100,
                capacity: 60,
                revision: store.frameTick,
              ),
            ],
          ),
        ),
        SectionCard(
          title: '核心温度',
          subtitle: 'GPU 温区 · 核心',
          child: Column(
            children: [
              InfoRow(
                label: 'GPU 核心 0',
                value: t0?.toStringAsFixed(1) ?? '—',
                unit: '°C',
                color: mioTempColor(context, t0),
              ),
              InfoRow(
                label: 'GPU 核心 1',
                value: t1?.toStringAsFixed(1) ?? '—',
                unit: '°C',
                color: mioTempColor(context, t1),
              ),
            ],
          ),
        ),
        SectionCard(
          title: '温度曲线',
          subtitle: 'GPU 核心 0 · 近 60s',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mioSparkline(
                values: tempHist,
                color: mioTempColor(context, t0),
                minScale: 80,
                capacity: 120,
                revision: store.frameTick,
              ),
              const SizedBox(height: 8),
              Text(
                '当前 ${t0?.toStringAsFixed(1) ?? '—'} °C',
                style: AppTextStyle.footnote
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
