import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/prism_ui.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_haptics.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_store_builder.dart';
import '../ui/mio_widgets.dart';
import 'thermal_explanations.dart';
import 'thermal_readings.dart';

class ThermalPage extends StatefulWidget {
  const ThermalPage({super.key, required this.store});
  final MioStore store;
  @override
  State<ThermalPage> createState() => _ThermalPageState();
}

class _ThermalPageState extends State<ThermalPage> {
  bool _showAllSensors = false;
  bool _showCooling = false;
  final Set<String> _expandedSensors = {};
  List<String> _sensorOrder = [];

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: widget.store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final store = widget.store;
    final scheme = context.colorScheme;
    final readings = mioThermalReadings(store.thermalAll, store.halTemps);
    final sensorReadings = _orderedSensors(readings);
    final battery = asDouble(store.battery['tempC']);
    final batteryTemperature = mioReadableTemperature(battery) ? battery : null;
    final status = asInt(store.frame['thermalStatus']);
    final statusAvailable = status != null && status >= 0 && status <= 6;
    final cooling = mioReadableCooling(store.cooling);
    final nonzero = cooling.where((c) => (asInt(c['cur']) ?? 0) > 0).length;

    return MioPageScaffold(
      title: '温度',
      store: store,
      useShellTopBar: true,
      onRefresh: () => store.refresh(force: true),
      children: [
        SectionCard(
          title: '温度概览',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (readings.isNotEmpty)
                _ThermalNote(
                  key: const ValueKey('thermal-note-highest'),
                  note:
                      '本次可读取的温区中，数值最高的一项。\n'
                      '${mioThermalSensorNote(readings.first.name)}',
                  child: MetricCell(
                    label: '最高可读温区',
                    value: readings.first.temperature.toStringAsFixed(1),
                    unit: '°C',
                    sub: readings.first.name,
                  ),
                ),
              if (batteryTemperature != null)
                _ThermalNote(
                  key: const ValueKey('thermal-note-battery'),
                  note: '电池温度表示电池监测接口上报的温度，单位为摄氏度（°C）。',
                  child: InfoRow(
                    label: '电池温度',
                    value: batteryTemperature.toStringAsFixed(1),
                    unit: '°C',
                  ),
                ),
              if (readings.isEmpty && batteryTemperature == null)
                const Text('当前未提供可读取的温度数据'),
            ],
          ),
        ),
        if (statusAvailable || cooling.isNotEmpty)
          SectionCard(
            title: '系统温控',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (statusAvailable)
                  _ThermalNote(
                    key: const ValueKey('thermal-note-status'),
                    note: mioThermalStatusNote(status),
                    child: InfoRow(
                      label: '热状态',
                      value: mioThermalStatusText(status),
                      color: status >= 3
                          ? scheme.error
                          : status > 0
                          ? const Color(0xFFE8930C)
                          : null,
                    ),
                  ),
                if (cooling.isNotEmpty) ...[
                  TextButton(
                    onPressed: () {
                      unawaited(MioHaptics.selection());
                      setState(() => _showCooling = !_showCooling);
                    },
                    child: Text(
                      _showCooling ? '收起冷却设备' : '冷却设备 · $nonzero 项状态非零',
                    ),
                  ),
                  MioUnfold(
                    open: _showCooling,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '非零项数：当前状态大于 0 的设备数。',
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                        for (final device in cooling)
                          _ThermalNote(
                            key: ValueKey(
                              'thermal-note-cooling:${device['id'] ?? device['name']}',
                            ),
                            note: mioCoolingStateNote(device['max'] != null),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      device['name']?.toString() ?? '未命名设备',
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    device['max'] == null
                                        ? '${device['cur']}'
                                        : '${device['cur']} / ${device['max']}',
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (readings.isNotEmpty)
          SectionCard(
            title: '温度传感器',
            contextMenuItems: [
              PopupMenuItem(
                label: '复制温度数据',
                onPressed: () => copyMioText(
                  readings
                      .map(
                        (r) =>
                            '${r.source} · ${r.name} · ${r.temperature} °C'
                            '${r.id == null ? '' : ' · id ${r.id}'}'
                            '${r.raw == null ? '' : ' · raw ${r.raw}'}',
                      )
                      .join('\n'),
                ),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final reading in sensorReadings.take(6))
                  _temperatureRow(reading, sensorReadings),
                if (sensorReadings.length > 6) ...[
                  MioUnfold(
                    open: _showAllSensors,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final reading in sensorReadings.skip(6))
                          _temperatureRow(reading, sensorReadings),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      unawaited(MioHaptics.selection());
                      setState(() => _showAllSensors = !_showAllSensors);
                    },
                    child: Text(
                      _showAllSensors
                          ? '收起传感器'
                          : '查看全部 ${sensorReadings.length} 个传感器',
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  String _sensorId(MioThermalReading reading) =>
      '${reading.source}:${reading.id ?? reading.name}';

  List<MioThermalReading> _orderedSensors(List<MioThermalReading> readings) {
    final liveIds = readings.map(_sensorId).toSet();
    _expandedSensors.retainAll(liveIds);
    if (_expandedSensors.isEmpty) {
      _sensorOrder.clear();
      return readings;
    }

    // Keep only identities: every row still uses this frame's live reading.
    _sensorOrder.removeWhere((id) => !liveIds.contains(id));
    final knownIds = _sensorOrder.toSet();
    _sensorOrder.addAll(readings.map(_sensorId).where(knownIds.add));
    final positions = {
      for (var i = 0; i < _sensorOrder.length; i++) _sensorOrder[i]: i,
    };
    return [...readings]..sort(
      (a, b) => positions[_sensorId(a)]!.compareTo(positions[_sensorId(b)]!),
    );
  }

  Widget _temperatureRow(
    MioThermalReading reading,
    List<MioThermalReading> displayedReadings,
  ) {
    final id = _sensorId(reading);
    return _ThermalNote(
      key: ValueKey('thermal-note-sensor:$id'),
      open: _expandedSensors.contains(id),
      onToggle: () => setState(() {
        if (_expandedSensors.remove(id)) {
          if (_expandedSensors.isEmpty) _sensorOrder.clear();
        } else {
          if (_expandedSensors.isEmpty) {
            _sensorOrder = displayedReadings.map(_sensorId).toList();
          }
          _expandedSensors.add(id);
        }
      }),
      note: mioThermalSensorNote(reading.name),
      child: _TemperatureRow(reading: reading),
    );
  }
}

class _ThermalNote extends StatefulWidget {
  const _ThermalNote({
    super.key,
    required this.note,
    required this.child,
    this.open,
    this.onToggle,
  });
  final String note;
  final Widget child;
  final bool? open;
  final VoidCallback? onToggle;

  @override
  State<_ThermalNote> createState() => _ThermalNoteState();
}

class _ThermalNoteState extends State<_ThermalNote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final open = widget.open ?? _open;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: open,
          hint: open ? '收起释义' : '展开释义',
          child: TextButton(
            style: const ButtonStyle(
              padding: EdgeInsets.zero,
              minimumSize: Size(0, 44),
            ),
            onPressed: () {
              unawaited(MioHaptics.selection());
              if (widget.onToggle != null) {
                widget.onToggle!();
              } else {
                setState(() => _open = !_open);
              }
            },
            child: Row(
              children: [
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: scheme.onSurface),
                    child: widget.child,
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: RotatedBox(
                    key: const ValueKey('thermal-note-disclosure'),
                    quarterTurns: open ? 2 : 0,
                    child: GlyphIcon(
                      AppGlyphs.chevronDown,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        MioUnfold(
          open: open,
          child: Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.25),
                    width: 2,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  widget.note,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TemperatureRow extends StatelessWidget {
  const _TemperatureRow({required this.reading});
  final MioThermalReading reading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(reading.name, style: AppTextStyle.subheadline.of(context)),
              Text(
                reading.source,
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '${reading.temperature.toStringAsFixed(1)} °C',
          style: AppTextStyle.subheadline
              .of(context, emphasized: true)
              .toTabular,
        ),
      ],
    ),
  );
}
