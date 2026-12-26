import 'package:cyberpunk_clock/models/ble/ble_scan_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BleScanState', () {
    test('has expected default values', () {
      const state = BleScanState();
      expect(state.devices, isEmpty);
      expect(state.isScanning, isFalse);
      expect(state.hasScanned, isFalse);
      expect(state.errorMessage, isNull);
    });

    test('copyWith updates hasScanned and clears errorMessage', () {
      const withError = BleScanState(
        hasScanned: true,
        errorMessage: 'scan failed',
      );

      final cleared = withError.copyWith(clearError: true);
      expect(cleared.hasScanned, isTrue);
      expect(cleared.errorMessage, isNull);
    });

    test('value equality and hashCode compare all fields', () {
      const device = BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO');
      const a = BleScanState(
        devices: [device],
        isScanning: true,
        hasScanned: true,
      );
      const b = BleScanState(
        devices: [device],
        isScanning: true,
        hasScanned: true,
      );
      const c = BleScanState(devices: [device], isScanning: true);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });
}
