import 'package:cyberpunk_clock/models/ble/ble_controller_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/models/ble/ble_timeouts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BleControllerState', () {
    test('has expected default values', () {
      const state = BleControllerState();
      expect(state.phase, BlePhase.idle);
      expect(state.devices, isEmpty);
      expect(state.hasScanned, isFalse);
      expect(state.deviceId, isNull);
      expect(state.error, isNull);
      expect(state.isBusy, isFalse);
      expect(state.isScanning, isFalse);
      expect(state.isConnected, isFalse);
      expect(state.needsRecovery, isFalse);
    });

    test('derived getters reflect every BlePhase', () {
      const cases = [
        (
          phase: BlePhase.idle,
          isBusy: false,
          isScanning: false,
          isConnected: false,
          needsRecovery: false,
        ),
        (
          phase: BlePhase.startingScan,
          isBusy: true,
          isScanning: false,
          isConnected: false,
          needsRecovery: false,
        ),
        (
          phase: BlePhase.scanning,
          isBusy: false,
          isScanning: true,
          isConnected: false,
          needsRecovery: false,
        ),
        (
          phase: BlePhase.stoppingScan,
          isBusy: true,
          isScanning: false,
          isConnected: false,
          needsRecovery: false,
        ),
        (
          phase: BlePhase.connecting,
          isBusy: true,
          isScanning: false,
          isConnected: false,
          needsRecovery: false,
        ),
        (
          phase: BlePhase.connected,
          isBusy: false,
          isScanning: false,
          isConnected: true,
          needsRecovery: false,
        ),
        (
          phase: BlePhase.disconnecting,
          isBusy: true,
          isScanning: false,
          isConnected: false,
          needsRecovery: false,
        ),
        (
          phase: BlePhase.recoveryRequired,
          isBusy: false,
          isScanning: false,
          isConnected: false,
          needsRecovery: true,
        ),
      ];

      for (final c in cases) {
        final state = BleControllerState(phase: c.phase);
        expect(state.isBusy, c.isBusy, reason: 'isBusy for ${c.phase}');
        expect(
          state.isScanning,
          c.isScanning,
          reason: 'isScanning for ${c.phase}',
        );
        expect(
          state.isConnected,
          c.isConnected,
          reason: 'isConnected for ${c.phase}',
        );
        expect(
          state.needsRecovery,
          c.needsRecovery,
          reason: 'needsRecovery for ${c.phase}',
        );
      }
    });

    test('copyWith clears deviceId and error when requested', () {
      const state = BleControllerState(
        phase: BlePhase.connected,
        devices: [BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO')],
        hasScanned: true,
        deviceId: 'aa:bb',
        error: BleException(code: BleErrorCode.unknown, message: 'err'),
      );

      final reset = state.copyWith(
        phase: BlePhase.idle,
        clearDeviceId: true,
        clearError: true,
      );

      expect(reset.phase, BlePhase.idle);
      expect(reset.hasScanned, isTrue);
      expect(reset.devices, hasLength(1));
      expect(reset.deviceId, isNull);
      expect(reset.error, isNull);
    });

    test('value equality and hashCode compare all fields', () {
      const device = BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO');
      const a = BleControllerState(
        phase: BlePhase.connected,
        devices: [device],
        hasScanned: true,
        deviceId: 'aa:bb',
      );
      const b = BleControllerState(
        phase: BlePhase.connected,
        devices: [device],
        hasScanned: true,
        deviceId: 'aa:bb',
      );
      const c = BleControllerState(
        phase: BlePhase.connected,
        devices: [device],
        hasScanned: true,
        deviceId: 'cc:dd',
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });

  group('BleException', () {
    test('displayMessage and toString use message or code.name', () {
      const withMessage = BleException(
        code: BleErrorCode.connectionTimeout,
        message: 'Timed out',
      );
      const withoutMessage = BleException(code: BleErrorCode.scanFailed);

      expect(withMessage.displayMessage, 'Timed out');
      expect(
        withMessage.toString(),
        'BleException(connectionTimeout): Timed out',
      );
      expect(withoutMessage.displayMessage, 'scanFailed');
      expect(withoutMessage.toString(), 'BleException(scanFailed)');
    });
  });

  group('BleTimeouts', () {
    test('has expected default durations and equality', () {
      const a = BleTimeouts();
      const b = BleTimeouts();
      const c = BleTimeouts(connect: Duration(seconds: 2));
      const d = BleTimeouts(scanDuration: Duration(seconds: 15));

      expect(a.startScan, const Duration(seconds: 5));
      expect(a.stopScan, const Duration(seconds: 5));
      expect(a.scanDuration, const Duration(seconds: 30));
      expect(a.connect, const Duration(seconds: 10));
      expect(a.disconnect, const Duration(seconds: 5));
      expect(a.statusCheck, const Duration(seconds: 3));
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a, isNot(equals(d)));
    });
  });
}
