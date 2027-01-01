import '../bridge/mio_bridge.dart';

bool mioReadableTemperature(double? value) =>
    value != null && value.isFinite && value >= -40 && value <= 150;

final _electricalZone = RegExp(
  r'^(?:pm[0-9]+[a-z0-9]*[-_])?(?:bcl[-_](?:lvl|level|voltage|current|percentage|percent)[0-9]*|ibat[-_]lvl[0-9]*|vbat|isense[-_]trim)$',
  caseSensitive: false,
);

bool _isElectricalZone(String name) => _electricalZone.hasMatch(name.trim());

bool _isElectricalType(dynamic value) =>
    [6, 7, 8].contains(asInt(value)) ||
    const {
      'BCL_VOLTAGE',
      'BCL_CURRENT',
      'BCL_PERCENT',
      'BCL_PERCENTAGE',
      '电压',
      '电流',
      '电量',
    }.contains(value?.toString().trim().toUpperCase());

class MioThermalReading {
  const MioThermalReading({
    required this.name,
    required this.temperature,
    required this.source,
    this.id,
    this.raw,
  });
  final String name;
  final double temperature;
  final String source;
  final int? id;
  final dynamic raw;
}

/// Never infer units from magnitude or merge differently named sensors.
List<MioThermalReading> mioThermalReadings(
  List<Map<String, dynamic>> zones,
  List<Map<String, dynamic>> hal,
) {
  final readings = <MioThermalReading>[];
  final names = <String>{};
  final electricalNames = <String>{};
  final temperatureNames = <String>{};
  for (final sensor in hal) {
    final name = sensor['name']?.toString().trim().toLowerCase() ?? '';
    if (name.isEmpty || sensor['type'] == null) continue;
    if (_isElectricalType(sensor['type'])) {
      electricalNames.add(name);
    } else {
      temperatureNames.add(name);
    }
  }
  final nonTemperatureNames = electricalNames.difference(temperatureNames);
  for (final zone in zones) {
    final name = zone['name']?.toString().trim() ?? '';
    if (_isElectricalZone(name) ||
        nonTemperatureNames.contains(name.toLowerCase())) {
      continue;
    }
    final value = asDouble(zone['tempC']);
    if (!mioReadableTemperature(value)) continue;
    final id = asInt(zone['id']);
    if (name.isNotEmpty) names.add(name.toLowerCase());
    readings.add(
      MioThermalReading(
        name: name.isEmpty ? '热区 ${id ?? readings.length}' : name,
        temperature: value!,
        source: '内核',
        id: id,
        raw: zone['raw'],
      ),
    );
  }
  for (final sensor in hal) {
    if (_isElectricalType(sensor['type'])) continue;
    final value = asDouble(sensor['tempC']);
    if (!mioReadableTemperature(value)) continue;
    final name = sensor['name']?.toString().trim() ?? '';
    if (_isElectricalZone(name)) continue;
    if (name.isNotEmpty && !names.add(name.toLowerCase())) continue;
    readings.add(
      MioThermalReading(
        name: name.isEmpty ? '系统温度 ${readings.length + 1}' : name,
        temperature: value!,
        source: '系统',
      ),
    );
  }
  readings.sort((a, b) {
    final temperature = b.temperature.compareTo(a.temperature);
    return temperature != 0 ? temperature : a.name.compareTo(b.name);
  });
  return readings;
}

List<Map<String, dynamic>> mioReadableCooling(
  List<Map<String, dynamic>> devices,
) => devices
    .where((device) {
      final current = asInt(device['cur']);
      final maximum = asInt(device['max']);
      return current != null &&
          current >= 0 &&
          (maximum == null || (maximum >= 0 && current <= maximum));
    })
    .toList(growable: false);
