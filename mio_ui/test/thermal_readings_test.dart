import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/pages/thermal_readings.dart';

void main() {
  test(
    'cold readings are valid; malformed and non-temperature data are not',
    () {
      final readings = mioThermalReadings(
        [
          {'id': 1, 'name': 'cpu', 'tempC': 0},
          {'id': 2, 'name': 'skin', 'tempC': -12.5},
          {'id': 3, 'name': 'bad', 'tempC': 500},
          {'id': 4, 'name': 'nan', 'tempC': double.nan},
        ],
        [
          {'name': 'usb-port', 'type': 4, 'tempC': 31},
          {'name': 'bcl', 'type': 6, 'tempC': 3.8},
          {'name': 'bcl-current', 'type': 'BCL_CURRENT', 'tempC': 20},
        ],
      );
      expect(readings.map((r) => r.name), ['usb-port', 'cpu', 'skin']);
      expect(readings.map((r) => r.temperature), [31.0, 0.0, -12.5]);
    },
  );

  test('exact-name HAL duplicates yield to current kernel readings', () {
    final readings = mioThermalReadings(
      [
        {'id': 1, 'name': 'cpu', 'tempC': 48},
        {'id': 2, 'name': 'cpu', 'tempC': 46},
      ],
      [
        {'name': 'CPU', 'type': 0, 'tempC': 70},
        {'name': 'cpu-little', 'type': 0, 'tempC': 40},
      ],
    );
    expect(readings.map((r) => r.temperature), [48.0, 46.0, 40.0]);
    expect(readings.first.source, '内核');
  });

  test('chip-prefixed electrical zones are excluded from both sources', () {
    const electricalNames = [
      'pm8350b-ibat-lvl0',
      'pm8350c-bcl-lvl1',
      'PM8350B_IBAT_LVL0',
      'PM8350C_BCL_LVL1',
      'pm8998-vbat',
      'pm8350b-isense_trim',
      'ibat-lvl0',
      'bcl-current',
      'vbat',
      'isense_trim',
    ];
    for (final name in electricalNames) {
      expect(
        mioThermalReadings([
          {'name': name, 'tempC': 31},
        ], const []),
        isEmpty,
        reason: 'kernel $name is an electrical measurement',
      );
      expect(
        mioThermalReadings(const [], [
          {'name': name, 'tempC': 31},
        ]),
        isEmpty,
        reason: 'HAL $name is an electrical measurement',
      );
    }
  });

  test('unknown and PMIC temperatures retain zero and negative readings', () {
    const names = [
      'socd',
      'soc-thermal',
      'pm8350b-therm',
      'pm8998_tz',
      'vendor-custom-sensor',
      'bcl-therm',
      'pm8350b-ibat-lvl0-temperature',
    ];
    final readings = mioThermalReadings([
      for (var i = 0; i < names.length; i++)
        {'id': i, 'name': names[i], 'tempC': i.isEven ? 0 : -12.5},
    ], const []);
    expect(readings.map((r) => r.name), unorderedEquals(names));
    expect(readings.where((r) => r.temperature == 0), hasLength(4));
    expect(readings.where((r) => r.temperature == -12.5), hasLength(3));
    expect(
      mioThermalReadings(const [], [
        {'name': 'vendor-percent', 'type': 'BCL_PERCENTAGE', 'tempC': 31},
      ]),
      isEmpty,
    );
  });

  test('matching electrical HAL types provide evidence for unknown names', () {
    for (final type in [6, 7, 8, 'BCL_VOLTAGE', 'BCL_PERCENTAGE']) {
      expect(
        mioThermalReadings(
          [
            {'name': 'socd', 'tempC': 33},
            {'name': 'other-device-socd', 'tempC': -5},
          ],
          [
            {'name': 'SOCD', 'type': type, 'tempC': 33},
          ],
        ).map((r) => r.name),
        ['other-device-socd'],
      );
    }
  });

  test('a genuine HAL temperature prevents ambiguous name suppression', () {
    final readings = mioThermalReadings(
      [
        {'name': 'socd', 'tempC': 0},
      ],
      [
        {'name': 'SOCD', 'type': 8, 'tempC': 50},
        {'name': 'socd', 'type': 13, 'tempC': 32},
      ],
    );
    expect(readings.map((r) => r.name), ['socd']);
    expect(readings.single.temperature, 0);
    expect(readings.single.source, '内核');
  });

  test('cooling retains valid state without inventing a maximum', () {
    final devices = mioReadableCooling([
      {'name': 'unknown-maximum', 'cur': 2},
      {'name': 'off', 'cur': 0, 'max': 0},
      {'name': 'bad', 'cur': 5, 'max': 2},
      {'name': 'unreadable', 'max': 10},
      {'name': 'negative', 'cur': -1, 'max': 10},
    ]);
    expect(devices.map((d) => d['name']), ['unknown-maximum', 'off']);
  });
}
