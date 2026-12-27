import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_controller_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_transition.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('evaluateBleTransition table', () {
    const busyPhases = [
      BlePhase.startingScan,
      BlePhase.stoppingScan,
      BlePhase.connecting,
      BlePhase.disconnecting,
    ];

    final expected = <BlePhase, Map<BleUserAction, BleActionDecision>>{
      BlePhase.idle: {
        BleUserAction.startScan: const BleActionDecision.allowed(
          BlePhase.startingScan,
        ),
        BleUserAction.stopScan: const BleActionDecision.noOp(),
        BleUserAction.connect: const BleActionDecision.allowed(
          BlePhase.connecting,
        ),
        BleUserAction.disconnect: const BleActionDecision.noOp(),
        BleUserAction.recover: const BleActionDecision.noOp(),
        BleUserAction.clearScannedDevices: const BleActionDecision.allowed(
          BlePhase.idle,
        ),
      },
      BlePhase.scanning: {
        BleUserAction.startScan: const BleActionDecision.noOp(),
        BleUserAction.stopScan: const BleActionDecision.allowed(
          BlePhase.stoppingScan,
        ),
        BleUserAction.connect: const BleActionDecision.allowed(
          BlePhase.connecting,
        ),
        BleUserAction.disconnect: const BleActionDecision.noOp(),
        BleUserAction.recover: const BleActionDecision.noOp(),
        BleUserAction.clearScannedDevices: const BleActionDecision.rejected(
          BleRejectionReason.cannotClearWhileScanning,
        ),
      },
      BlePhase.connected: {
        BleUserAction.startScan: const BleActionDecision.rejected(
          BleRejectionReason.cannotScanWhileConnected,
        ),
        BleUserAction.stopScan: const BleActionDecision.noOp(),
        BleUserAction.connect: const BleActionDecision.noOp(),
        BleUserAction.disconnect: const BleActionDecision.allowed(
          BlePhase.disconnecting,
        ),
        BleUserAction.recover: const BleActionDecision.noOp(),
        BleUserAction.clearScannedDevices: const BleActionDecision.allowed(
          BlePhase.connected,
        ),
      },
      BlePhase.recoveryRequired: {
        BleUserAction.startScan: const BleActionDecision.rejected(
          BleRejectionReason.recoveryRequired,
        ),
        BleUserAction.stopScan: const BleActionDecision.rejected(
          BleRejectionReason.recoveryRequired,
        ),
        BleUserAction.connect: const BleActionDecision.rejected(
          BleRejectionReason.recoveryRequired,
        ),
        BleUserAction.disconnect: const BleActionDecision.rejected(
          BleRejectionReason.recoveryRequired,
        ),
        BleUserAction.recover: const BleActionDecision.allowed(
          BlePhase.recoveryRequired,
        ),
        BleUserAction.clearScannedDevices: const BleActionDecision.rejected(
          BleRejectionReason.recoveryRequired,
        ),
      },
      for (final phase in busyPhases)
        phase: {
          for (final action in BleUserAction.values)
            action: const BleActionDecision.rejected(BleRejectionReason.busy),
        },
    };

    for (final phase in BlePhase.values) {
      for (final action in BleUserAction.values) {
        test('$phase + $action', () {
          final state = BleControllerState(
            phase: phase,
            deviceId: phase == BlePhase.connected ? 'aa:bb' : null,
          );
          final decision = evaluateBleTransition(
            state: state,
            action: action,
            deviceId: action == BleUserAction.connect ? 'aa:bb' : null,
            availability: BleAvailabilityState.poweredOn,
          );

          expect(decision, expected[phase]![action]);
        });
      }
    }

    test('connected + connect compares normalized IDs', () {
      const state = BleControllerState(
        phase: BlePhase.connected,
        deviceId: 'aa:bb',
      );

      expect(
        evaluateBleTransition(
          state: state,
          action: BleUserAction.connect,
          deviceId: '  AA:BB  ',
          availability: BleAvailabilityState.poweredOn,
        ),
        const BleActionDecision.noOp(),
      );

      expect(
        evaluateBleTransition(
          state: state,
          action: BleUserAction.connect,
          deviceId: 'cc:dd',
          availability: BleAvailabilityState.poweredOn,
        ),
        const BleActionDecision.rejected(
          BleRejectionReason.alreadyConnectedToAnotherDevice,
        ),
      );
    });

    test('connect rejects null, empty, and whitespace deviceId', () {
      for (final phase in [
        BlePhase.idle,
        BlePhase.scanning,
        BlePhase.connected,
      ]) {
        for (final invalidId in <String?>[null, '', '   ']) {
          final decision = evaluateBleTransition(
            state: BleControllerState(
              phase: phase,
              deviceId: phase == BlePhase.connected ? 'aa:bb' : null,
            ),
            action: BleUserAction.connect,
            deviceId: invalidId,
            availability: BleAvailabilityState.poweredOn,
          );
          expect(
            decision,
            const BleActionDecision.rejected(
              BleRejectionReason.invalidDeviceId,
            ),
            reason: 'phase=$phase, deviceId=$invalidId',
          );
        }
      }
    });

    test('guard priority: state table > invalidDeviceId > bluetoothOff', () {
      expect(
        evaluateBleTransition(
          state: const BleControllerState(phase: BlePhase.recoveryRequired),
          action: BleUserAction.connect,
          deviceId: '',
          availability: BleAvailabilityState.poweredOff,
        ),
        const BleActionDecision.rejected(BleRejectionReason.recoveryRequired),
      );

      expect(
        evaluateBleTransition(
          state: const BleControllerState(phase: BlePhase.connecting),
          action: BleUserAction.connect,
          deviceId: '',
          availability: BleAvailabilityState.poweredOff,
        ),
        const BleActionDecision.rejected(BleRejectionReason.busy),
      );

      expect(
        evaluateBleTransition(
          state: const BleControllerState(
            phase: BlePhase.connected,
            deviceId: 'aa:bb',
          ),
          action: BleUserAction.startScan,
          availability: BleAvailabilityState.poweredOff,
        ),
        const BleActionDecision.rejected(
          BleRejectionReason.cannotScanWhileConnected,
        ),
      );

      expect(
        evaluateBleTransition(
          state: const BleControllerState(
            phase: BlePhase.connected,
            deviceId: 'aa:bb',
          ),
          action: BleUserAction.connect,
          deviceId: 'cc:dd',
          availability: BleAvailabilityState.poweredOff,
        ),
        const BleActionDecision.rejected(
          BleRejectionReason.alreadyConnectedToAnotherDevice,
        ),
      );

      expect(
        evaluateBleTransition(
          state: const BleControllerState(),
          action: BleUserAction.connect,
          deviceId: '   ',
          availability: BleAvailabilityState.poweredOff,
        ),
        const BleActionDecision.rejected(BleRejectionReason.invalidDeviceId),
      );
    });

    test('bluetooth unavailability only rejects startScan and connect', () {
      const nonPoweredOn = [
        BleAvailabilityState.unknown,
        BleAvailabilityState.resetting,
        BleAvailabilityState.unsupported,
        BleAvailabilityState.unauthorized,
        BleAvailabilityState.poweredOff,
      ];

      for (final availability in nonPoweredOn) {
        expect(
          evaluateBleTransition(
            state: const BleControllerState(),
            action: BleUserAction.startScan,
            availability: availability,
          ),
          const BleActionDecision.rejected(
            BleRejectionReason.bluetoothUnavailable,
          ),
        );

        expect(
          evaluateBleTransition(
            state: const BleControllerState(),
            action: BleUserAction.connect,
            deviceId: 'aa:bb',
            availability: availability,
          ),
          const BleActionDecision.rejected(
            BleRejectionReason.bluetoothUnavailable,
          ),
        );

        expect(
          evaluateBleTransition(
            state: const BleControllerState(phase: BlePhase.scanning),
            action: BleUserAction.stopScan,
            availability: availability,
          ),
          const BleActionDecision.allowed(BlePhase.stoppingScan),
        );

        expect(
          evaluateBleTransition(
            state: const BleControllerState(
              phase: BlePhase.connected,
              deviceId: 'aa:bb',
            ),
            action: BleUserAction.disconnect,
            availability: availability,
          ),
          const BleActionDecision.allowed(BlePhase.disconnecting),
        );

        expect(
          evaluateBleTransition(
            state: const BleControllerState(phase: BlePhase.recoveryRequired),
            action: BleUserAction.recover,
            availability: availability,
          ),
          const BleActionDecision.allowed(BlePhase.recoveryRequired),
        );

        expect(
          evaluateBleTransition(
            state: const BleControllerState(),
            action: BleUserAction.clearScannedDevices,
            availability: availability,
          ),
          const BleActionDecision.allowed(BlePhase.idle),
        );
      }
    });

    test('null availability skips Bluetooth check', () {
      expect(
        evaluateBleTransition(
          state: const BleControllerState(),
          action: BleUserAction.startScan,
        ),
        const BleActionDecision.allowed(BlePhase.startingScan),
      );

      expect(
        evaluateBleTransition(
          state: const BleControllerState(),
          action: BleUserAction.connect,
          deviceId: 'aa:bb',
        ),
        const BleActionDecision.allowed(BlePhase.connecting),
      );
    });
  });
}
