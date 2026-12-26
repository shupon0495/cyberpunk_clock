import 'package:cyberpunk_clock/models/ble/ble_connection_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BleConnectionState', () {
    test('getters reflect connection status', () {
      const disconnected = BleConnectionState();
      const connecting = BleConnectionState(
        status: BleConnectionStatus.connecting,
        deviceId: 'aa:bb',
      );
      const connected = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: 'aa:bb',
      );
      const disconnecting = BleConnectionState(
        status: BleConnectionStatus.disconnecting,
        deviceId: 'aa:bb',
      );

      expect(disconnected.isConnected, isFalse);
      expect(disconnected.isBusy, isFalse);
      expect(connecting.isConnected, isFalse);
      expect(connecting.isBusy, isTrue);
      expect(connected.isConnected, isTrue);
      expect(connected.isBusy, isFalse);
      expect(disconnecting.isConnected, isFalse);
      expect(disconnecting.isBusy, isTrue);
    });

    test('copyWith clears deviceId and errorMessage when requested', () {
      const state = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: 'aa:bb',
        errorMessage: 'error',
      );

      final reset = state.copyWith(
        status: BleConnectionStatus.disconnected,
        clearDeviceId: true,
        clearError: true,
      );

      expect(reset.status, BleConnectionStatus.disconnected);
      expect(reset.deviceId, isNull);
      expect(reset.errorMessage, isNull);
    });

    test('value equality and hashCode compare all fields', () {
      const a = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: 'aa:bb',
      );
      const b = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: 'aa:bb',
      );
      const c = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: 'cc:dd',
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });
}
