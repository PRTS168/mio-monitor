import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/pages/monitor_address.dart';

void main() {
  test('manual endpoints preserve host and explicit port', () {
    expect(parseMonitorAddress(' 192.168.1.9 '), (
      host: '192.168.1.9',
      port: 45810,
    ));
    expect(parseMonitorAddress('mio.local:50000'), (
      host: 'mio.local',
      port: 50000,
    ));
    expect(parseMonitorAddress('localhost:1'), (host: 'localhost', port: 1));
    expect(parseMonitorAddress('[2001:db8::8]:65535'), (
      host: '2001:db8::8',
      port: 65535,
    ));
    expect(parseMonitorAddress('2001:db8::8'), (
      host: '2001:db8::8',
      port: 45810,
    ));
    expect(parseMonitorAddress('[fe80::1%wlan0]:45810'), (
      host: 'fe80::1%wlan0',
      port: 45810,
    ));
  });

  test('invalid input never silently changes the destination or port', () {
    for (final input in [
      '',
      ':45810',
      'host:',
      'host:abc',
      'host:0',
      'host:65536',
      '999.1.1.1',
      '192.168.1',
      'https://mio.local',
      'host/path',
      '[2001:db8::1',
      '[2001:db8::1]tail',
      '[192.168.1.1]:80',
      '[not:ipv6]:80',
      '[fe80::1%]:80',
      '-mio.local',
      'mio..local',
    ]) {
      expect(
        () => parseMonitorAddress(input),
        throwsFormatException,
        reason: input,
      );
    }
  });
}
