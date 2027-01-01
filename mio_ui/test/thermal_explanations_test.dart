import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/pages/thermal_explanations.dart';

void main() {
  test('CPU names explain the reading without claiming a core mapping', () {
    for (final name in ['cpu-0-1', 'cpu-0-0', 'CPU0', 'vendor_cpu_2']) {
      final note = mioThermalSensorNote(name);
      expect(note, startsWith('$name：'));
      expect(note, contains('CPU 是中央处理器'));
      expect(note, contains('CPU 相关测温点的温度'));
      expect(note, contains('数字后缀是设备驱动的标识，不能直接当作核心编号'));
      expect(note, isNot(contains('第 0')));
      expect(note, isNot(contains('结温')));
    }
    expect(mioThermalSensorNote('cpu-thermal'), isNot(contains('数字后缀')));
  });

  test('CPUSS names explain the CPU subsystem and driver identifiers', () {
    for (final name in ['cpuss1-therm', 'vendor_cpuss_2', 'CPUSS-0-1']) {
      final note = mioThermalSensorNote(name);
      expect(note, startsWith('$name：'));
      expect(note, contains('CPUSS 指 CPU 子系统'));
      expect(note, contains('不能直接当作核心编号'));
    }
  });

  test('known names explain the component with clear token boundaries', () {
    const examples = {
      'gpu-thermal': 'GPU 是图形处理器',
      'GPUSS0': 'GPU 是图形处理器',
      'battery-therm': 'battery / batt 指电池',
      'batt_therm': 'battery / batt 指电池',
      'vts_skin': 'skin 指设备表面温区',
      'usb-port': 'USB 指通用串行总线接口',
      'pmic-therm': 'PMIC 是电源管理芯片',
      'PM8350B-THERM': 'PMIC 是电源管理芯片',
      'soc-thermal': 'SoC 是集成 CPU、GPU 等模块的主芯片',
      'ddr0': 'DDR 指运行内存相关模块',
      'modem-0': 'modem 指负责移动通信的调制解调器',
      'tsens_tz_sensor1': 'TSENS 是温度传感器模块',
    };
    for (final entry in examples.entries) {
      final note = mioThermalSensorNote(entry.key);
      expect(note, startsWith('${entry.key}：'), reason: entry.key);
      expect(note, contains(entry.value), reason: entry.key);
      expect(note, contains('温度'), reason: entry.key);
    }
  });

  test(
    'unknown and partial names retain their name without guessing a part',
    () {
      for (final name in [
        'socd',
        'quiet-therm',
        'vendor-new-zone',
        'mycpu0',
        'cpuish',
        'gpussense',
        'batteryless',
        'skinny',
        'usbpd',
        'pmicontrol',
        'pm-therm',
      ]) {
        final note = mioThermalSensorNote(name);
        expect(note, startsWith('$name 是设备上报的温区名称'), reason: name);
        expect(note, contains('此值是该温区的温度'), reason: name);
        expect(note, contains('无法仅凭它确定对应部件或位置'), reason: name);
      }
      expect(mioThermalSensorNote('  cpu-0-1  '), startsWith('cpu-0-1：'));
      expect(mioThermalSensorNote(''), startsWith('未命名温区 是设备上报的温区名称'));
    },
  );

  test('thermal status notes describe the current Android severity level', () {
    const labels = ['正常', '轻度', '中度', '重度', '临界', '紧急', '关机保护'];
    for (var status = 0; status < labels.length; status++) {
      final note = mioThermalStatusNote(status);
      expect(note, startsWith('${labels[status]}：'));
      expect(note, isNot(contains('°C')));
    }
    expect(mioThermalStatusNote(-1), '系统未提供可识别的热状态。');
    expect(mioThermalStatusNote(7), '系统未提供可识别的热状态。');
  });

  test(
    'cooling state notes explain index values without implying a percentage',
    () {
      final withMaximum = mioCoolingStateNote(true);
      final withoutMaximum = mioCoolingStateNote(false);
      expect(withMaximum, contains('左侧是驱动当前采用的冷却状态编号'));
      expect(withMaximum, contains('右侧是最大状态编号'));
      expect(withoutMaximum, contains('设备未提供最大状态'));
      for (final note in [withMaximum, withoutMaximum]) {
        expect(note, contains('0 表示未启用该设备的冷却措施'));
        expect(note, contains('编号不代表降频或性能损失百分比'));
      }
    },
  );
}
