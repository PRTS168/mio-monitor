import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/ui/mio_widgets.dart';

void main() {
  test('mioZoneGroupOf handles raw kernel names and localized names', () {
    expect(mioZoneGroupOf('cpu-0-0'), 'CPU');
    expect(mioZoneGroupOf('CPU 核心 3'), 'CPU');
    expect(mioZoneGroupOf('gpu-0'), 'GPU');
    expect(mioZoneGroupOf('GPU 结温'), 'GPU');
    expect(mioZoneGroupOf('ddr-0'), 'NPU / 内存 / 多媒体');
    expect(mioZoneGroupOf('内存 LPDDR5X'), 'NPU / 内存 / 多媒体');
    expect(mioZoneGroupOf('battery'), '射频 / 充电 / 外壳');
    expect(mioZoneGroupOf('电池电芯'), '射频 / 充电 / 外壳');
    expect(mioZoneGroupOf('skin-therm'), '射频 / 充电 / 外壳');
    expect(mioZoneGroupOf('soc-therm'), '其他');
  });

  test('mioZoneNameZh localizes raw kernel names case-insensitively', () {
    expect(mioZoneNameZh('CPU-0-0'), contains('CPU'));
    expect(mioZoneNameZh('gpu-0'), contains('GPU'));
    expect(mioZoneNameZh('battery').isNotEmpty, isTrue);
    expect(mioZoneNameZh('CPU 核心 1'), 'CPU 核心 1');
  });
}
