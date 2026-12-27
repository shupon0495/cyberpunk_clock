import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BleScannedDevice', () {
    test('displayName returns trimmed name when present', () {
      const device = BleScannedDevice(
        deviceId: 'aa:bb',
        name: '  KEIKO Clock  ',
      );
      expect(device.displayName, 'KEIKO Clock');
    });

    test('displayName falls back to deviceId when name is null or blank', () {
      const nullName = BleScannedDevice(deviceId: 'aa:bb');
      const blankName = BleScannedDevice(deviceId: 'cc:dd', name: '   ');

      expect(nullName.displayName, 'aa:bb');
      expect(blankName.displayName, 'cc:dd');
    });

    test('copyWith updates specified fields only', () {
      const original = BleScannedDevice(
        deviceId: 'aa:bb',
        name: 'KEIKO',
        rssi: -70,
        services: ['180f'],
      );
      final updated = original.copyWith(rssi: -50);

      expect(updated.deviceId, 'aa:bb');
      expect(updated.name, 'KEIKO');
      expect(updated.rssi, -50);
      expect(updated.services, ['180f']);
    });

    test('value equality and hashCode compare all fields', () {
      const a = BleScannedDevice(
        deviceId: 'aa:bb',
        name: 'KEIKO',
        rssi: -60,
        services: ['180f'],
      );
      const b = BleScannedDevice(
        deviceId: 'aa:bb',
        name: 'KEIKO',
        rssi: -60,
        services: ['180f'],
      );
      const c = BleScannedDevice(
        deviceId: 'aa:bb',
        name: 'KEIKO',
        rssi: -65,
        services: ['180f'],
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });
}
