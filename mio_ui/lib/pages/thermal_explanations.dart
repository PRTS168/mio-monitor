RegExp _sensorName(String token) =>
    RegExp('(?:^|[^a-z0-9])(?:$token)(?=\$|[^a-z0-9])', caseSensitive: false);

final _cpuName = _sensorName(r'cpu(?:ss)?[0-9]*');
final _numberedCpuName = _sensorName(r'cpu(?:ss)?(?:[-_]?[0-9]+)+');
final _cpuSubsystemName = _sensorName(r'cpuss[0-9]*');

final _sensorNotes = <RegExp, String>{
  _sensorName(r'gpu(?:ss)?[0-9]*'): 'GPU 是图形处理器；此值是 GPU 相关测温点的温度，具体位置由设备定义。',
  _sensorName(r'battery[0-9]*|batt[0-9]*'):
      'battery / batt 指电池；此值是电池相关测温点的温度，通常用于电池和充电温控。',
  _sensorName(r'skin[0-9]*'): 'skin 指设备表面温区；此值用于反映机身表面温度，也可能是系统估算值。',
  _sensorName(r'usb[0-9]*'): 'USB 指通用串行总线接口；此值是 USB 接口相关温区的温度，具体测点由设备定义。',
  _sensorName(r'pmic[0-9]*|pm[0-9]+[a-z0-9]*'):
      'PMIC 是电源管理芯片，PM 加数字通常是芯片型号；此值是该芯片相关测温点的温度。',
  _sensorName(r'soc[0-9]*'): 'SoC 是集成 CPU、GPU 等模块的主芯片；此值是其相关温区的温度，具体测点由设备定义。',
  _sensorName(r'ddr[0-9]*'): 'DDR 指运行内存相关模块；此值是内存相关温区的温度，具体测点由设备定义。',
  _sensorName(r'modem[0-9]*'): 'modem 指负责移动通信的调制解调器；此值是通信模块相关温区的温度。',
  _sensorName(r'tsens[0-9]*'): 'TSENS 是温度传感器模块；此值是它上报的测温点温度，名称中的编号不能直接确定对应部件。',
};

String mioThermalSensorNote(String name) {
  final sensor = name.trim();
  final label = sensor.isEmpty ? '未命名温区' : sensor;
  if (_cpuName.hasMatch(sensor)) {
    final meaning = _cpuSubsystemName.hasMatch(sensor)
        ? 'CPUSS 指 CPU 子系统（中央处理器相关模块）'
        : 'CPU 是中央处理器';
    final numbering = _numberedCpuName.hasMatch(sensor)
        ? '数字后缀是设备驱动的标识，不能直接当作核心编号。'
        : '';
    return '$label：$meaning；此值是 CPU 相关测温点的温度，具体位置由设备定义。$numbering';
  }
  for (final entry in _sensorNotes.entries) {
    if (entry.key.hasMatch(sensor)) return '$label：${entry.value}';
  }
  return '$label 是设备上报的温区名称；此值是该温区的温度。名称没有通用定义，无法仅凭它确定对应部件或位置。';
}

String mioThermalStatusNote(int status) => switch (status) {
  0 => '正常：系统报告当前没有热压力。',
  1 => '轻度：系统开始出现热压力，通常尚不影响使用。',
  2 => '中度：系统热压力升高，可能已影响性能。',
  3 => '重度：系统热压力较大，性能受到明显影响。',
  4 => '临界：系统已采取应对过热的措施，以维持设备运行。',
  5 => '紧急：部分关键功能可能因过热停止，设备能力受限。',
  6 => '关机保护：系统报告需要立即关机的热状态。',
  _ => '系统未提供可识别的热状态。',
};

String mioCoolingStateNote(bool hasMaximum) => hasMaximum
    ? '左侧是驱动当前采用的冷却状态编号，右侧是最大状态编号。0 表示未启用该设备的冷却措施；编号不代表降频或性能损失百分比。'
    : '此值是驱动当前采用的冷却状态编号，0 表示未启用该设备的冷却措施。设备未提供最大状态；编号不代表降频或性能损失百分比。';
