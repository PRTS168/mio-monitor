import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph_icon.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/mio_store_builder.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/mio_list_item.dart';
import '../ui/mio_haptics.dart';
import '../ui/mio_overlays.dart';
import '../ui/mio_widgets.dart';
import 'monitor_address.dart';
import 'remote_device_page.dart';

/// 监控端（分支 MonitorScreen 整页布局，设置页“监控其他设备”进入）：
/// 扫描与自动连接开关 + 手动添加 IP + 富信息设备卡片列表（点击进设备详情整页）
class MonitorPage extends StatefulWidget {
  const MonitorPage({super.key, required this.store});

  final MioStore store;

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> {
  bool _manualBusy = false;

  @override
  void initState() {
    super.initState();
    if (!widget.store.remoteScanning) {
      widget.store.startMonitorScan();
    }
  }

  Future<void> _addManual(BuildContext context) async {
    if (_manualBusy) return;
    setState(() => _manualBusy = true);
    try {
      await _showManualDialog(context);
    } catch (_) {
      if (mounted) showMioBanner('添加设备失败，请重试', level: BannerLevel.warning);
    } finally {
      if (mounted) setState(() => _manualBusy = false);
    }
  }

  Future<void> _showManualDialog(BuildContext context) async {
    final controller = TextEditingController();
    bool? confirmed;
    String? inputError;
    late final String text;
    try {
      confirmed = await showFloatingDialog<bool>(
        context: context,
        child: StatefulBuilder(
          builder: (dialogCtx, updateDialog) => AlertDialog(
            title: '手动添加设备',
            hasFields: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '输入被监控设备的局域网 IP 与端口（默认端口 45810）',
                  style: AppTextStyle.footnote
                      .of(dialogCtx)
                      .copyWith(color: dialogCtx.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  onChanged: (_) {
                    if (inputError != null)
                      updateDialog(() => inputError = null);
                  },
                  decoration: InputDecoration(
                    hintText: '192.168.1.20 或 [IPv6]:端口',
                    errorText: inputError,
                    errorMaxLines: 3,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  try {
                    parseMonitorAddress(controller.text);
                    Navigator.of(dialogCtx).pop(true);
                  } on FormatException catch (failure) {
                    updateDialog(() => inputError = failure.message);
                    MioHaptics.warning();
                  }
                },
                child: const Text('添加'),
              ),
            ],
          ),
        ),
      );
      text = controller.text.trim();
    } finally {
      controller.dispose();
    }
    if (!mounted || confirmed != true) return;
    if (text.isEmpty) return;
    final endpoint = parseMonitorAddress(text);
    final msg = await widget.store.manualAddDevice(
      endpoint.host,
      endpoint.port,
    );
    if (!mounted) return;
    showMioBanner(msg, level: bannerLevelFromMessage(msg));
  }

  @override
  Widget build(BuildContext context) =>
      MioStoreBuilder(store: widget.store, builder: _buildBody);

  Widget _buildBody(BuildContext context) {
    final store = widget.store;
    final remote = store.remote;
    final devices = store.remoteDevices;

    return MioPageScaffold(
      title: '监控端',
      store: store,
      actions: [
        IconButtonData(
          glyph: AppGlyphs.add,
          tooltip: '添加设备',
          onPressed: _manualBusy ? null : () => _addManual(context),
        ),
      ],
      children: [
        mioAnimatedSection(
          title: '局域网发现',
          items: [
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.radar),
              title: const Text('mDNS 自动发现'),
              subtitle: Text(
                store.remoteScanning ? '正在扫描局域网中的 Agent 服务…' : '扫描已暂停',
              ),
              trailing: mioChoiceTrailing(
                context,
                store.remoteScanning ? '停止扫描' : '开始扫描',
              ),
              onTap: () async {
                if (store.remoteScanning) {
                  await store.stopMonitorScan();
                } else {
                  await store.startMonitorScan();
                }
                if (mounted) setState(() {});
              },
            ),
            MioListItem.toggle(
              title: const Text('自动连接已发现设备'),
              value: asBool(remote['autoConnect']),
              onChanged: (v) => store.setMonitorAutoConnect(v),
            ),
            MioListItem.toggle(
              title: const Text('断线自动重连'),
              value: asBool(remote['autoReconnect'], true),
              onChanged: (v) => store.setMonitorAutoReconnect(v),
            ),
            MioListItem(
              leading: const GlyphIcon(AppGlyphs.addCircle),
              title: const Text('手动添加 IP 地址'),
              subtitle: const Text('跨网段或 mDNS 受限时直接指定 IP:端口'),
              trailing: mioChoiceTrailing(context, '添加'),
              onTap: _manualBusy ? null : () => _addManual(context),
            ),
          ],
        ),

        mioAnimatedSection(
          title: '设备列表 (${devices.length})',
          last: true,
          items: [
            if (devices.isEmpty)
              MioListItem(
                key: const ValueKey('monitor_devices_empty'),
                leading: const GlyphIcon(AppGlyphs.wifiOff),
                title: const Text('暂未发现被监控设备'),
                subtitle: const Text('确保另一台设备已在“被监控模式”中启动服务，或手动添加 IP'),
                onTap: _manualBusy ? null : () => _addManual(context),
              ),
            for (final d in devices) _buildDeviceCard(context, d),
          ],
        ),
      ],
    );
  }

  Widget _buildDeviceCard(BuildContext context, Map<String, dynamic> d) {
    final scheme = context.colorScheme;
    final store = widget.store;
    final key = d['key']?.toString() ?? '';
    final state = d['state']?.toString() ?? 'IDLE';
    final online = state == 'ONLINE' || state == 'CONNECTED';
    final connecting = state == 'CONNECTING';
    // Native payload: {key,host,port,serviceName,state,latencyMs,info{},snap{}}
    // where snap = {cpuTotal, gpuBusy, gpuFreq, gpuTemp, hal[], battery{...}, mem{...}, priv}.
    final info = asMap(d['info']);
    final snap = asMap(d['snap']);
    final bat = asMap(snap['battery']);
    final mem = asMap(snap['mem']);
    final displayName = (d['name'] ?? info['name'] ?? d['serviceName'] ?? '')
        .toString();
    final displayModel = (d['model'] ?? info['model'] ?? '').toString();

    final cpu = asDouble(snap['cpuTotal']) ?? asDouble(snap['cpuTotalPercent']);
    double? maxT = asDouble(asMap(snap['maxThermal'])['tempC']);
    if (maxT == null) {
      for (final h in asList(snap['hal'])) {
        final t = asDouble(asMap(h)['tempC']);
        if (t != null && t > (maxT ?? -1)) maxT = t;
      }
    }
    maxT ??= asDouble(snap['gpuTemp']) ?? asDouble(bat['tempC']);
    final soc = asInt(bat['capacity']);
    final gpuMhz =
        asDouble(snap['gpuFreq'])?.toInt() ??
        asDouble(asMap(snap['gpu'])['freqMHz'])?.toInt();
    final memUsed = asDouble(mem['usedPercent']);
    final pw = (asDouble(bat['uiPowerW']) ?? asDouble(bat['powerW']))?.abs();
    final lat = asInt(d['latencyMs']);

    final stateColor = state == 'ERROR'
        ? const Color(0xFFE5484D)
        : scheme.onSurfaceVariant;
    final stateText = online
        ? '在线'
        : (connecting ? '连接中' : (state == 'ERROR' ? '连接失败' : '离线'));
    final pv = (snap['priv']?.toString() ?? '').toUpperCase();
    final priv = (pv == 'ROOT' || pv == 'R')
        ? 'R'
        : ((pv == 'SHIZUKU' || pv == 'S')
              ? 'S'
              : (snap['rootAvailable'] == true
                    ? 'R'
                    : ((snap['shizukuAuthorized'] == true ||
                              snap['shizukuActive'] == true)
                          ? 'S'
                          : '免提权')));

    return SectionCard(
      key: ValueKey(
        'monitor_device_${key.isNotEmpty ? key : '$displayName@${d['host']}:${d['port']}'}',
      ),
      onPressed: () {
        mioPushFullPage(RemoteDevicePage(store: store, deviceKey: key));
      },
      contextMenuItems: [
        PopupMenuItem(
          label: '重新连接',
          glyph: AppGlyphs.refresh,
          onPressed: () => store.connectDevice(key),
        ),
        PopupMenuItem(
          label: '移除设备',
          glyph: AppGlyphs.close,
          danger: true,
          onPressed: () => store.removeDevice(key),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName.isNotEmpty ? displayName : '未命名设备',
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        displayModel,
                        '${d['host'] ?? ''}:${d['port'] ?? 45810}',
                        priv,
                      ].where((value) => value.isNotEmpty).join(' · '),
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                stateText,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: stateColor),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // HeroCell 三格：CPU 占用 / 温度 / 电量
          Row(
            children: [
              Expanded(
                child: MetricCell(
                  label: 'CPU',
                  value: cpu?.toStringAsFixed(0) ?? '—',
                  unit: '%',
                  color: scheme.onSurface,
                  valueFontSize: 24,
                ),
              ),
              Expanded(
                child: MetricCell(
                  label: '温度',
                  value: maxT?.toStringAsFixed(1) ?? '—',
                  unit: '°C',
                  color: mioTempColor(context, maxT),
                  valueFontSize: 24,
                ),
              ),
              Expanded(
                child: MetricCell(
                  label: '电量',
                  value: soc == null ? '—' : '$soc',
                  unit: '%',
                  valueFontSize: 24,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 9, thickness: 1),
          const SizedBox(height: 8),
          // MiniInfoGrid
          Row(
            children: [
              Expanded(
                child: Text(
                  'GPU ${gpuMhz != null ? '${gpuMhz}MHz' : '—'}',
                  style: AppTextStyle.caption2
                      .of(context)
                      .toTabular
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  '内存 ${memUsed?.toStringAsFixed(0) ?? '—'}%',
                  style: AppTextStyle.caption2
                      .of(context)
                      .toTabular
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  '功率 ${pw != null ? '${pw.toStringAsFixed(1)}W' : '—'}',
                  style: AppTextStyle.caption2
                      .of(context)
                      .toTabular
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              Text(
                lat != null ? '${lat}ms' : '',
                style: AppTextStyle.caption2
                    .of(context)
                    .toTabular
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          if (!online && !connecting) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => store.connectDevice(key),
                child: const Text('连接'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
