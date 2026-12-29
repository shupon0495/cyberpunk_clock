import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_controller_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_native_connection_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/models/ble/ble_timeouts.dart';
import 'package:cyberpunk_clock/models/ble/ble_transition.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_availability_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_ble_service.dart';

void main() {
  const shortTimeouts = BleTimeouts(
    startScan: Duration(milliseconds: 30),
    stopScan: Duration(milliseconds: 30),
    connect: Duration(milliseconds: 30),
    disconnect: Duration(milliseconds: 30),
    statusCheck: Duration(milliseconds: 30),
  );

  late FakeBleService fakeService;
  late ProviderContainer container;

  setUp(() {
    fakeService = FakeBleService();
    container = ProviderContainer(
      overrides: [
        bleServiceProvider.overrideWithValue(fakeService),
        bleTimeoutsProvider.overrideWithValue(shortTimeouts),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await fakeService.dispose();
  });

  BleController controller() => container.read(bleControllerProvider.notifier);
  BleControllerState readState() => container.read(bleControllerProvider);

  Future<void> flushAsync() async {
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('starts in idle empty state', () {
    expect(readState(), const BleControllerState());
    expect(readState().phase, BlePhase.idle);
    expect(readState().devices, isEmpty);
    expect(readState().hasScanned, isFalse);
    expect(readState().deviceId, isNull);
    expect(readState().error, isNull);
  });

  test('keeps connected state alive after listener is closed', () async {
    final sub = container.listen(bleControllerProvider, (_, _) {});
    await controller().connect('aa:bb');
    sub.close();

    await Future<void>.delayed(Duration.zero);

    expect(readState().phase, BlePhase.connected);
    expect(readState().deviceId, 'aa:bb');
  });

  test('startScan transitions idle -> startingScan -> scanning and updates '
      'devices by normalized id', () async {
    final startCompleter = Completer<void>();
    fakeService.startScanCompleter = startCompleter;

    final startFuture = controller().startScan(
      serviceUuids: const ['180f'],
      skipDuplicates: true,
    );
    expect(readState().phase, BlePhase.startingScan);

    await Future<void>.delayed(Duration.zero);
    expect(fakeService.startScanCallCount, 1);
    expect(fakeService.lastServiceUuids, ['180f']);
    expect(fakeService.lastSkipDuplicates, isTrue);

    startCompleter.complete();
    final decision = await startFuture;
    expect(decision, const BleActionDecision.allowed(BlePhase.startingScan));
    expect(readState().phase, BlePhase.scanning);
    expect(readState().hasScanned, isTrue);
    expect(readState().error, isNull);

    fakeService
      ..emitScanDevice(
        const BleScannedDevice(deviceId: 'AA:BB', name: 'KEIKO-1', rssi: -70),
      )
      ..emitScanDevice(
        const BleScannedDevice(deviceId: 'cc:dd', name: 'KEIKO-2', rssi: -80),
      )
      ..emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO-1', rssi: -55),
      );
    await Future<void>.delayed(Duration.zero);

    final devices = readState().devices;
    expect(devices, hasLength(2));
    expect(devices[0].rssi, -55);
    expect(devices[1].deviceId, 'cc:dd');
  });

  test(
    'buffers devices discovered before startScan future completes and discards '
    'them on failure',
    () async {
      final startCompleter = Completer<void>();
      fakeService.startScanCompleter = startCompleter;

      final startFuture = controller().startScan(skipDuplicates: true);
      await Future<void>.delayed(Duration.zero);
      expect(readState().phase, BlePhase.startingScan);

      fakeService
        ..emitScanDevice(
          const BleScannedDevice(deviceId: 'AA:BB', name: 'KEIKO-1', rssi: -75),
        )
        ..emitScanDevice(
          const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO-1', rssi: -52),
        )
        ..emitScanDevice(
          const BleScannedDevice(deviceId: 'cc:dd', name: 'KEIKO-2', rssi: -68),
        );
      await Future<void>.delayed(Duration.zero);
      expect(readState().devices, isEmpty);

      startCompleter.complete();
      await startFuture;

      expect(readState().phase, BlePhase.scanning);
      expect(readState().devices, hasLength(2));
      expect(readState().devices[0].rssi, -52);
      expect(readState().devices[1].deviceId, 'cc:dd');

      // Now verify failure discards buffered devices.
      await controller().stopScan();
      final failCompleter = Completer<void>();
      fakeService
        ..startScanCompleter = failCompleter
        ..startScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Start failed',
        )
        ..isScanningResults.add(false);

      final failFuture = controller().startScan();
      await Future<void>.delayed(Duration.zero);
      fakeService.emitScanDevice(
        const BleScannedDevice(deviceId: 'ee:ff', name: 'STALE'),
      );
      await Future<void>.delayed(Duration.zero);
      failCompleter.complete();
      await failFuture;

      expect(readState().phase, BlePhase.idle);
      expect(readState().devices, isEmpty);
      expect(readState().error?.code, BleErrorCode.scanFailed);
    },
  );

  test(
    'handles scanStream error received before startScan future completes',
    () async {
      final startCompleter = Completer<void>();
      fakeService.startScanCompleter = startCompleter;

      final startFuture = controller().startScan();
      await Future<void>.delayed(Duration.zero);
      expect(readState().phase, BlePhase.startingScan);

      fakeService
        ..emitScanDevice(
          const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO'),
        )
        ..emitScanError(
          const BleException(
            code: BleErrorCode.scanFailed,
            message: 'Early stream error',
          ),
        );
      await Future<void>.delayed(Duration.zero);

      startCompleter.complete();
      await startFuture;

      expect(fakeService.stopScanCallCount, 1);
      expect(readState().phase, BlePhase.idle);
      expect(readState().devices, isEmpty);
      expect(readState().error?.message, 'Early stream error');
    },
  );

  test(
    'synchronously rejects rapid double taps without queueing or overwriting '
    'existing error',
    () async {
      final permCompleter = Completer<void>();
      final firstFail = Completer<void>();
      fakeService
        ..ensurePermissionsCompleter = firstFail
        ..ensurePermissionsError = const BleException(
          code: BleErrorCode.permissionDenied,
          message: 'Denied',
        );
      final failedStart = controller().startScan();
      firstFail.complete();
      await failedStart;
      expect(readState().error?.message, 'Denied');

      fakeService
        ..ensurePermissionsError = null
        ..ensurePermissionsCompleter = permCompleter;
      final startFuture = controller().startScan();
      expect(readState().phase, BlePhase.startingScan);

      final rejectedStart = await controller().startScan();
      final rejectedStop = await controller().stopScan();
      final rejectedConnect = await controller().connect('aa:bb');
      final rejectedDisconnect = await controller().disconnect();
      final rejectedRecover = await controller().recover();
      final rejectedClear = controller().clearScannedDevices();

      for (final decision in [
        rejectedStart,
        rejectedStop,
        rejectedConnect,
        rejectedDisconnect,
        rejectedRecover,
        rejectedClear,
      ]) {
        expect(
          decision,
          const BleActionDecision.rejected(BleRejectionReason.busy),
        );
      }
      expect(fakeService.ensurePermissionsCallCount, 2);
      expect(fakeService.startScanCallCount, 0);

      permCompleter.complete();
      await startFuture;
      expect(readState().phase, BlePhase.scanning);
      expect(fakeService.startScanCallCount, 1);
    },
  );

  test('permission wait does not time out and prevents duplicate permission '
      'prompts', () async {
    final permCompleter = Completer<void>();
    fakeService.ensurePermissionsCompleter = permCompleter;

    final startFuture = controller().startScan();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(readState().phase, BlePhase.startingScan);
    expect(readState().error, isNull);
    expect(fakeService.ensurePermissionsCallCount, 1);

    final duplicate = await controller().startScan();
    expect(
      duplicate,
      const BleActionDecision.rejected(BleRejectionReason.busy),
    );
    expect(fakeService.ensurePermissionsCallCount, 1);

    permCompleter.complete();
    await startFuture;
    expect(readState().phase, BlePhase.scanning);
  });

  test(
    'startScan returns to idle with bluetoothUnavailable when Bluetooth is off',
    () async {
      fakeService.initialAvailability = BleAvailabilityState.poweredOff;

      await controller().startScan();

      expect(readState().phase, BlePhase.idle);
      expect(readState().hasScanned, isFalse);
      expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
      expect(fakeService.startScanCallCount, 0);
    },
  );

  test(
    'startScan explicit failure reconciles with isScanning and cleans up once',
    () async {
      // Case 1: isScanning returns false -> idle.
      fakeService
        ..startScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Scan failed',
        )
        ..isScanningResults.add(false);
      await controller().startScan();
      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.scanFailed);
      expect(fakeService.stopScanCallCount, 0);

      // Case 2: isScanning true -> 1x stopScan -> isScanning false -> idle.
      fakeService
        ..startScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Transient start error',
        )
        ..isScanningResults.addAll([true, false]);
      await controller().startScan();
      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.message, 'Transient start error');
      expect(fakeService.stopScanCallCount, 1);

      // Case 3: isScanning still true after cleanup -> recoveryRequired.
      fakeService
        ..startScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Still scanning',
        )
        ..isScanningResults.addAll([true, true]);
      await controller().startScan();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.message, 'Still scanning');
      expect(fakeService.stopScanCallCount, 2);
    },
  );

  test(
    'startScan timeout stays in recoveryRequired until late completion, then '
    'stops and auto-recovers to idle keeping error',
    () async {
      final startCompleter = Completer<void>();
      fakeService.startScanCompleter = startCompleter;

      await controller().startScan();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
      expect(fakeService.stopScanCallCount, 0);

      // While native startScan is still in-flight, new actions are rejected.
      expect(
        await controller().startScan(),
        const BleActionDecision.rejected(BleRejectionReason.recoveryRequired),
      );
      expect(
        await controller().connect('aa:bb'),
        const BleActionDecision.rejected(BleRejectionReason.recoveryRequired),
      );

      // Late completion triggers cleanup stopScan -> isScanning false -> idle.
      startCompleter.complete();
      await flushAsync();

      expect(fakeService.stopScanCallCount, 1);
      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
    },
  );

  test(
    'startScan timeout stays in recoveryRequired if late cleanup fails',
    () async {
      final startCompleter = Completer<void>();
      fakeService
        ..startScanCompleter = startCompleter
        ..stopScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Cleanup failed',
        )
        ..autoUpdateNativeState = false
        ..nativeIsScanning = true;

      await controller().startScan();
      expect(readState().phase, BlePhase.recoveryRequired);

      startCompleter.complete();
      await flushAsync();

      expect(fakeService.stopScanCallCount, 1);
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
    },
  );

  test(
    'startScan failure enters recoveryRequired if isScanning fails',
    () async {
      fakeService
        ..startScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Start failed',
        )
        ..isScanningError = const BleException(
          code: BleErrorCode.operationTimeout,
          message: 'Query failed',
        );

      await controller().startScan();

      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.message, 'Start failed');
    },
  );

  test('stopScan failure restores scanning and allows retry', () async {
    await controller().startScan();

    fakeService
      ..stopScanError = const BleException(
        code: BleErrorCode.scanFailed,
        message: 'Stop failed',
      )
      ..nativeIsScanning = true;
    await controller().stopScan();

    expect(readState().phase, BlePhase.scanning);
    expect(readState().error?.message, 'Stop failed');

    // Scan stream should still be active after restoration.
    fakeService.emitScanDevice(
      const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(readState().devices, hasLength(1));

    // Retry stopScan succeeds.
    fakeService.stopScanError = null;
    await controller().stopScan();
    expect(readState().phase, BlePhase.idle);
    expect(readState().hasScanned, isTrue);
    expect(readState().devices, hasLength(1));
    expect(readState().error, isNull);
  });

  test(
    'stopScan timeout waits for late completion and auto-recovers to idle',
    () async {
      await controller().startScan();
      final stopCompleter = Completer<void>();
      fakeService.stopScanCompleter = stopCompleter;

      await controller().stopScan();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.operationTimeout);

      // Late completion stops native scan and re-checks isScanning -> idle.
      stopCompleter.complete();
      await flushAsync();

      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
    },
  );

  test(
    'stopScan timeout late failure restores scanning when still active',
    () async {
      await controller().startScan();
      final stopCompleter = Completer<void>();
      fakeService
        ..stopScanCompleter = stopCompleter
        ..stopScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Late stop error',
        )
        ..nativeIsScanning = true;

      await controller().stopScan();
      expect(readState().phase, BlePhase.recoveryRequired);

      stopCompleter.complete();
      await flushAsync();

      expect(readState().phase, BlePhase.scanning);
      expect(readState().error?.code, BleErrorCode.operationTimeout);

      // Scan stream restored.
      fakeService.emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(readState().devices, hasLength(1));
    },
  );

  test(
    'stopScan failure goes to idle if native scan already stopped',
    () async {
      await controller().startScan();
      fakeService
        ..stopScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Already stopped',
        )
        ..nativeIsScanning = false;

      await controller().stopScan();

      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.message, 'Already stopped');
    },
  );

  test(
    'stopScan failure goes to recoveryRequired if isScanning throws',
    () async {
      await controller().startScan();
      fakeService
        ..stopScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Stop failed',
        )
        ..isScanningError = const BleException(
          code: BleErrorCode.unknown,
          message: 'Query failed',
        );

      await controller().stopScan();

      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.message, 'Stop failed');
    },
  );

  test('clearScannedDevices obeys state rules', () async {
    await controller().startScan();
    fakeService.emitScanDevice(
      const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO'),
    );
    await Future<void>.delayed(Duration.zero);

    expect(
      controller().clearScannedDevices(),
      const BleActionDecision.rejected(
        BleRejectionReason.cannotClearWhileScanning,
      ),
    );
    expect(readState().devices, hasLength(1));

    await controller().stopScan();
    expect(
      controller().clearScannedDevices(),
      const BleActionDecision.allowed(BlePhase.idle),
    );
    expect(readState().devices, isEmpty);
    expect(readState().hasScanned, isFalse);

    await controller().connect('aa:bb');
    expect(
      controller().clearScannedDevices(),
      const BleActionDecision.allowed(BlePhase.connected),
    );
    expect(readState().phase, BlePhase.connected);
    expect(readState().deviceId, 'aa:bb');
  });

  test(
    'connect normalizes id, treats same id as noOp, and rejects another id',
    () async {
      await controller().connect('  AA:BB  ');
      expect(readState().phase, BlePhase.connected);
      expect(readState().deviceId, 'aa:bb');
      expect(fakeService.connectedDeviceIds, ['aa:bb']);

      final sameId = await controller().connect('aa:bb');
      expect(sameId, const BleActionDecision.noOp());
      expect(fakeService.connectedDeviceIds, ['aa:bb']);

      final otherId = await controller().connect('cc:dd');
      expect(
        otherId,
        const BleActionDecision.rejected(
          BleRejectionReason.alreadyConnectedToAnotherDevice,
        ),
      );
      expect(fakeService.disconnectedDeviceIds, isEmpty);
      expect(fakeService.connectedDeviceIds, ['aa:bb']);
      expect(readState().deviceId, 'aa:bb');
    },
  );

  test(
    'connect from scanning stops scan first and never exposes idle phase',
    () async {
      final phases = <BlePhase>[];
      final sub = container.listen(
        bleControllerProvider,
        (_, next) => phases.add(next.phase),
      );
      addTearDown(sub.close);

      await controller().startScan();
      phases.clear();

      final stopCompleter = Completer<void>();
      fakeService.stopScanCompleter = stopCompleter;

      final connectFuture = controller().connect('aa:bb');
      await Future<void>.delayed(Duration.zero);

      expect(readState().phase, BlePhase.connecting);
      expect(fakeService.stopScanCallCount, 1);
      expect(fakeService.connectedDeviceIds, isEmpty);

      stopCompleter.complete();
      await connectFuture;

      expect(phases, [BlePhase.connecting, BlePhase.connected]);
      expect(phases, isNot(contains(BlePhase.idle)));
      expect(
        fakeService.callLog.indexOf('stopScan'),
        lessThan(fakeService.callLog.indexOf('connect:aa:bb')),
      );
    },
  );

  test('connect from scanning does not call connect if stopScan times out and '
      'auto-recovers on late stop completion', () async {
    await controller().startScan();
    final stopCompleter = Completer<void>();
    fakeService.stopScanCompleter = stopCompleter;

    await controller().connect('aa:bb');

    expect(fakeService.connectedDeviceIds, isEmpty);
    expect(readState().phase, BlePhase.recoveryRequired);
    expect(readState().deviceId, isNull);
    expect(readState().error?.code, BleErrorCode.operationTimeout);

    stopCompleter.complete();
    await flushAsync();

    expect(readState().phase, BlePhase.idle);
    expect(readState().error?.code, BleErrorCode.operationTimeout);
  });

  test(
    'connect from scanning does not call connect if stopScan fails',
    () async {
      await controller().startScan();
      fakeService
        ..stopScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Stop failed',
        )
        ..nativeIsScanning = true;

      await controller().connect('aa:bb');

      expect(fakeService.connectedDeviceIds, isEmpty);
      expect(readState().phase, BlePhase.scanning);
      expect(readState().deviceId, isNull);
      expect(readState().error?.message, 'Stop failed');

      fakeService.emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(readState().devices, hasLength(1));
    },
  );

  test('connect from scanning enters recoveryRequired if stopScan fails and '
      'isScanning throws', () async {
    await controller().startScan();
    fakeService
      ..stopScanError = const BleException(
        code: BleErrorCode.scanFailed,
        message: 'Stop failed',
      )
      ..isScanningError = const BleException(
        code: BleErrorCode.unknown,
        message: 'Query failed',
      );

    await controller().connect('aa:bb');

    expect(fakeService.connectedDeviceIds, isEmpty);
    expect(readState().phase, BlePhase.recoveryRequired);
    expect(readState().deviceId, isNull);
  });

  test(
    'connect timeout stays in recoveryRequired until late completion, then '
    'disconnects and auto-recovers to idle keeping connectionTimeout',
    () async {
      final connectCompleter = Completer<void>();
      fakeService.connectCompleter = connectCompleter;

      await controller().connect('aa:bb');
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error?.code, BleErrorCode.connectionTimeout);

      // Cannot start connecting another device while aa:bb is still in-flight.
      expect(
        await controller().connect('cc:dd'),
        const BleActionDecision.rejected(BleRejectionReason.recoveryRequired),
      );
      expect(fakeService.connectedDeviceIds, ['aa:bb']);

      connectCompleter.complete();
      await flushAsync();

      expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
      expect(readState().phase, BlePhase.idle);
      expect(readState().deviceId, isNull);
      expect(readState().error?.code, BleErrorCode.connectionTimeout);
    },
  );

  test('connect explicit failure reconciles with native connection', () async {
    // Case 1: native state is already connected -> sync success.
    fakeService
      ..connectError = const BleException(
        code: BleErrorCode.connectionFailed,
        message: 'Transient',
      )
      ..getConnectionStateResults.add(BleNativeConnectionState.connected);

    await controller().connect('aa:bb');
    expect(readState().phase, BlePhase.connected);
    expect(readState().deviceId, 'aa:bb');
    expect(readState().error, isNull);

    fakeService.emitConnectionChange(
      const BleConnectionEvent(
        deviceId: 'aa:bb',
        isConnected: false,
        errorCode: BleErrorCode.deviceDisconnected,
        errorMessage: 'Link lost',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(readState().phase, BlePhase.idle);

    // Case 2: connecting -> 1x disconnect -> disconnected -> idle.
    fakeService
      ..disconnectedDeviceIds.clear()
      ..getConnectionStateResults.addAll([
        BleNativeConnectionState.connecting,
        BleNativeConnectionState.disconnected,
      ]);
    await controller().connect('cc:dd');
    expect(fakeService.disconnectedDeviceIds, ['cc:dd']);
    expect(readState().phase, BlePhase.idle);
    expect(readState().deviceId, isNull);
    expect(readState().error?.code, BleErrorCode.connectionFailed);

    // Case 3: stays connecting -> recoveryRequired.
    fakeService
      ..disconnectedDeviceIds.clear()
      ..getConnectionStateResults.addAll([
        BleNativeConnectionState.connecting,
        BleNativeConnectionState.connecting,
      ]);
    await controller().connect('ee:ff');
    expect(fakeService.disconnectedDeviceIds, ['ee:ff']);
    expect(readState().phase, BlePhase.recoveryRequired);
    expect(readState().deviceId, 'ee:ff');
    expect(readState().error?.code, BleErrorCode.connectionFailed);
  });

  test(
    'connect failure enters recoveryRequired when status check throws',
    () async {
      fakeService
        ..connectError = const BleException(
          code: BleErrorCode.connectionFailed,
          message: 'Failed',
        )
        ..getConnectionStateError = const BleException(
          code: BleErrorCode.operationTimeout,
          message: 'Status timeout',
        );

      await controller().connect('aa:bb');

      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error?.code, BleErrorCode.connectionFailed);
    },
  );

  test(
    'disconnect detects silent non-disconnect and restores monitoring',
    () async {
      await controller().connect('aa:bb');

      fakeService.disconnectLeavesConnected = true;
      await controller().disconnect();

      expect(readState().phase, BlePhase.connected);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error, isNotNull);

      fakeService.emitConnectionChange(
        const BleConnectionEvent(
          deviceId: 'aa:bb',
          isConnected: false,
          errorCode: BleErrorCode.deviceDisconnected,
          errorMessage: 'Link dropped',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(readState().phase, BlePhase.idle);
      expect(readState().deviceId, isNull);
      expect(readState().error?.message, 'Link dropped');
    },
  );

  test(
    'disconnect timeout waits for late completion and auto-recovers',
    () async {
      await controller().connect('aa:bb');
      final disconnectCompleter = Completer<void>();
      fakeService.disconnectCompleter = disconnectCompleter;

      await controller().disconnect();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error?.code, BleErrorCode.operationTimeout);

      disconnectCompleter.complete();
      await flushAsync();

      expect(readState().phase, BlePhase.idle);
      expect(readState().deviceId, isNull);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
    },
  );

  test(
    'disconnect timeout late non-disconnect restores connected monitoring',
    () async {
      await controller().connect('aa:bb');
      final disconnectCompleter = Completer<void>();
      fakeService
        ..disconnectCompleter = disconnectCompleter
        ..disconnectLeavesConnected = true;

      await controller().disconnect();
      expect(readState().phase, BlePhase.recoveryRequired);

      disconnectCompleter.complete();
      await flushAsync();

      expect(readState().phase, BlePhase.connected);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error?.code, BleErrorCode.operationTimeout);

      fakeService.emitConnectionChange(
        const BleConnectionEvent(
          deviceId: 'aa:bb',
          isConnected: false,
          errorCode: BleErrorCode.deviceDisconnected,
          errorMessage: 'Later drop',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(readState().phase, BlePhase.idle);
    },
  );

  test(
    'disconnect enters recoveryRequired when state cannot be confirmed',
    () async {
      await controller().connect('aa:bb');
      fakeService.getConnectionStateResults.add(
        BleNativeConnectionState.disconnecting,
      );

      await controller().disconnect();

      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error, isNotNull);
    },
  );

  test(
    'recoveryRequired rejects all actions except recover and preserves error',
    () async {
      fakeService
        ..startScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Fatal scan error',
        )
        ..isScanningError = const BleException(
          code: BleErrorCode.operationTimeout,
          message: 'Query failed',
        );
      await controller().startScan();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.message, 'Fatal scan error');

      for (final decision in [
        await controller().startScan(),
        await controller().stopScan(),
        await controller().connect('aa:bb'),
        await controller().disconnect(),
        controller().clearScannedDevices(),
      ]) {
        expect(
          decision,
          const BleActionDecision.rejected(BleRejectionReason.recoveryRequired),
        );
      }
      expect(readState().error?.message, 'Fatal scan error');
    },
  );

  test(
    'recover stays in recoveryRequired if in-flight op exceeds statusCheck',
    () async {
      final startCompleter = Completer<void>();
      fakeService.startScanCompleter = startCompleter;

      await controller().startScan();
      expect(readState().phase, BlePhase.recoveryRequired);

      await controller().recover();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.operationTimeout);

      // Once the stuck startScan finally settles, auto-recovery cleans it up.
      startCompleter.complete();
      await flushAsync();
      expect(fakeService.stopScanCallCount, 1);
      expect(readState().phase, BlePhase.idle);
    },
  );

  test('recover waits for in-flight op finishing inside statusCheck and cleans '
      'up once without duplicate cleanup', () async {
    final startCompleter = Completer<void>();
    fakeService.startScanCompleter = startCompleter;

    await controller().startScan();
    expect(readState().phase, BlePhase.recoveryRequired);

    final recoverFuture = controller().recover();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    startCompleter.complete();
    await recoverFuture;
    await flushAsync();

    expect(fakeService.stopScanCallCount, 1);
    expect(readState().phase, BlePhase.idle);
    expect(readState().error, isNull);
  });

  test(
    'recover prevents concurrent double execution and reconciles states',
    () async {
      await controller().connect('aa:bb');
      fakeService.getConnectionStateError = const BleException(
        code: BleErrorCode.operationTimeout,
        message: 'Status error',
      );
      await controller().disconnect();
      expect(readState().phase, BlePhase.recoveryRequired);

      final queryCompleter = Completer<void>();
      fakeService
        ..getConnectionStateError = null
        ..isScanningCompleter = queryCompleter
        ..nativeIsScanning = false
        ..nativeConnectionStates['aa:bb'] =
            BleNativeConnectionState.disconnected;

      final firstRecover = controller().recover();
      final secondRecover = await controller().recover();
      expect(
        secondRecover,
        const BleActionDecision.rejected(BleRejectionReason.busy),
      );

      queryCompleter.complete();
      fakeService.isScanningCompleter = null;
      await firstRecover;

      expect(readState().phase, BlePhase.idle);
      expect(readState().deviceId, isNull);
      expect(readState().error, isNull);
    },
  );

  test(
    'recover reconciles to connected and resolves scan+connected conflict',
    () async {
      await controller().connect('aa:bb');
      fakeService.getConnectionStateError = const BleException(
        code: BleErrorCode.operationTimeout,
        message: 'Status error',
      );
      await controller().disconnect();
      expect(readState().phase, BlePhase.recoveryRequired);

      fakeService
        ..getConnectionStateError = null
        ..nativeIsScanning = true
        ..nativeConnectionStates['aa:bb'] = BleNativeConnectionState.connected;

      await controller().recover();

      expect(fakeService.stopScanCallCount, 1);
      expect(readState().phase, BlePhase.connected);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error, isNull);

      fakeService.emitConnectionChange(
        const BleConnectionEvent(
          deviceId: 'aa:bb',
          isConnected: false,
          errorCode: BleErrorCode.deviceDisconnected,
          errorMessage: 'Dropped',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(readState().phase, BlePhase.idle);
    },
  );

  test('recover reconciles to scanning and restores scan stream', () async {
    fakeService
      ..startScanError = const BleException(
        code: BleErrorCode.scanFailed,
        message: 'Start failed',
      )
      ..isScanningError = const BleException(
        code: BleErrorCode.operationTimeout,
        message: 'Query failed',
      );
    await controller().startScan();
    expect(readState().phase, BlePhase.recoveryRequired);

    fakeService
      ..isScanningError = null
      ..nativeIsScanning = true;
    await controller().recover();

    expect(readState().phase, BlePhase.scanning);
    expect(readState().error, isNull);

    fakeService.emitScanDevice(
      const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(readState().devices, hasLength(1));
  });

  test('recover stays in recoveryRequired if verification fails', () async {
    fakeService
      ..startScanError = const BleException(
        code: BleErrorCode.scanFailed,
        message: 'Start failed',
      )
      ..isScanningError = const BleException(
        code: BleErrorCode.operationTimeout,
        message: 'Still unreachable',
      );
    await controller().startScan();
    expect(readState().phase, BlePhase.recoveryRequired);

    await controller().recover();

    expect(readState().phase, BlePhase.recoveryRequired);
    expect(readState().error?.message, 'Still unreachable');
  });

  test('recover cleans up transitional connecting state once', () async {
    await controller().connect('aa:bb');
    fakeService.getConnectionStateResults.add(
      BleNativeConnectionState.connecting,
    );
    await controller().disconnect();
    expect(readState().phase, BlePhase.recoveryRequired);

    fakeService
      ..disconnectedDeviceIds.clear()
      ..nativeIsScanning = false
      ..getConnectionStateResults.addAll([
        BleNativeConnectionState.connecting,
        BleNativeConnectionState.disconnected,
      ]);

    await controller().recover();

    expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
    expect(readState().phase, BlePhase.idle);
    expect(readState().deviceId, isNull);
    expect(readState().error, isNull);
  });

  test('scanStream error stops native scan and verifies state', () async {
    await controller().startScan();
    fakeService.emitScanError(
      const BleException(
        code: BleErrorCode.scanFailed,
        message: 'Stream exploded',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(fakeService.stopScanCallCount, 1);
    expect(readState().phase, BlePhase.idle);
    expect(readState().error?.message, 'Stream exploded');

    await controller().startScan();
    fakeService
      ..autoUpdateNativeState = false
      ..nativeIsScanning = true
      ..emitScanError(
        const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Stream stuck',
        ),
      );
    await Future<void>.delayed(Duration.zero);

    expect(readState().phase, BlePhase.recoveryRequired);
    expect(readState().error?.message, 'Stream stuck');
  });

  test(
    'connectionChangeStream error keeps target and continues monitoring',
    () async {
      await controller().connect('aa:bb');

      fakeService.emitConnectionError(
        'aa:bb',
        const BleException(
          code: BleErrorCode.connectionTimeout,
          message: 'Transient error',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(readState().phase, BlePhase.connected);
      expect(readState().deviceId, 'aa:bb');
      expect(readState().error?.message, 'Transient error');

      fakeService.emitConnectionChange(
        const BleConnectionEvent(
          deviceId: 'aa:bb',
          isConnected: false,
          errorCode: BleErrorCode.deviceDisconnected,
          errorMessage: 'Link dropped',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(readState().phase, BlePhase.idle);
      expect(readState().deviceId, isNull);
      expect(readState().error?.code, BleErrorCode.deviceDisconnected);
      expect(readState().error?.message, 'Link dropped');
    },
  );

  test('OS disconnect during connecting cleans up late connect completion and '
      'returns to idle', () async {
    final connectCompleter = Completer<void>();
    fakeService.connectCompleter = connectCompleter;

    final connectFuture = controller().connect('aa:bb');
    await Future<void>.delayed(Duration.zero);
    expect(readState().phase, BlePhase.connecting);

    fakeService.emitConnectionChange(
      const BleConnectionEvent(
        deviceId: 'aa:bb',
        isConnected: false,
        errorCode: BleErrorCode.deviceDisconnected,
        errorMessage: 'Dropped mid-connect',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    connectCompleter.complete();
    await connectFuture;

    expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
    expect(readState().phase, BlePhase.idle);
    expect(readState().deviceId, isNull);
    expect(readState().error?.message, 'Dropped mid-connect');
  });

  test('OS disconnect during connecting cleans up when connect fails even if '
      'native state reports connected', () async {
    final connectCompleter = Completer<void>();
    fakeService
      ..connectCompleter = connectCompleter
      ..connectError = const BleException(
        code: BleErrorCode.connectionFailed,
        message: 'Connect failed',
      )
      ..getConnectionStateResults.addAll([
        BleNativeConnectionState.connected,
        BleNativeConnectionState.disconnected,
      ]);

    final connectFuture = controller().connect('aa:bb');
    await Future<void>.delayed(Duration.zero);
    expect(readState().phase, BlePhase.connecting);

    fakeService.emitConnectionChange(
      const BleConnectionEvent(
        deviceId: 'aa:bb',
        isConnected: false,
        errorCode: BleErrorCode.deviceDisconnected,
        errorMessage: 'Dropped before fail',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    connectCompleter.complete();
    await connectFuture;

    expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
    expect(readState().phase, BlePhase.idle);
    expect(readState().deviceId, isNull);
    expect(readState().error?.message, 'Dropped before fail');
  });

  test('OS disconnect during getConnectionState after failed connect cleans up '
      'and returns to idle', () async {
    final statusCompleter = Completer<void>();
    fakeService
      ..connectError = const BleException(
        code: BleErrorCode.connectionFailed,
        message: 'Connect failed',
      )
      ..getConnectionStateCompleter = statusCompleter
      ..getConnectionStateResults.addAll([
        BleNativeConnectionState.connected,
        BleNativeConnectionState.connected,
        BleNativeConnectionState.disconnected,
      ]);

    final connectFuture = controller().connect('aa:bb');
    await Future<void>.delayed(Duration.zero);
    expect(fakeService.getConnectionStateCallCount, 1);

    fakeService.emitConnectionChange(
      const BleConnectionEvent(
        deviceId: 'aa:bb',
        isConnected: false,
        errorCode: BleErrorCode.deviceDisconnected,
        errorMessage: 'Dropped during status check',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    fakeService.getConnectionStateCompleter = null;
    statusCompleter.complete();
    await connectFuture;

    expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
    expect(readState().phase, BlePhase.idle);
    expect(readState().deviceId, isNull);
    expect(readState().error?.message, 'Dropped during status check');
  });

  test('disposing container mid-operation cancels timer and ignores late '
      'completion safely', () async {
    final startCompleter = Completer<void>();
    fakeService.startScanCompleter = startCompleter;

    final startFuture = controller().startScan();
    await Future<void>.delayed(Duration.zero);

    container.dispose();
    await expectLater(startFuture, completes);

    startCompleter.complete();
    await flushAsync();
    expect(fakeService.stopScanCallCount, 0);
  });

  group('scanDuration auto-stop timer', () {
    const autoStopTimeouts = BleTimeouts(
      startScan: Duration(milliseconds: 30),
      stopScan: Duration(milliseconds: 30),
      scanDuration: Duration(milliseconds: 120),
      connect: Duration(milliseconds: 30),
      disconnect: Duration(milliseconds: 30),
      statusCheck: Duration(milliseconds: 30),
    );

    late ProviderContainer timerContainer;

    setUp(() {
      timerContainer = ProviderContainer(
        overrides: [
          bleServiceProvider.overrideWithValue(fakeService),
          bleTimeoutsProvider.overrideWithValue(autoStopTimeouts),
        ],
      );
    });

    tearDown(() {
      timerContainer.dispose();
    });

    BleController timerController() =>
        timerContainer.read(bleControllerProvider.notifier);
    BleControllerState readTimerState() =>
        timerContainer.read(bleControllerProvider);

    test('automatically stops scan after scanDuration and transitions to idle '
        'keeping scanned devices', () async {
      await timerController().startScan();
      fakeService.emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(readTimerState().phase, BlePhase.scanning);
      expect(readTimerState().devices, hasLength(1));

      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();

      expect(fakeService.stopScanCallCount, 1);
      expect(readTimerState().phase, BlePhase.idle);
      expect(readTimerState().hasScanned, isTrue);
      expect(readTimerState().devices, hasLength(1));
      expect(readTimerState().error, isNull);
    });

    test('cancels auto-stop timer on manual stopScan and does not stop a '
        'subsequent scan early', () async {
      await timerController().startScan();
      await Future<void>.delayed(const Duration(milliseconds: 70));

      await timerController().stopScan();
      expect(fakeService.stopScanCallCount, 1);
      expect(readTimerState().phase, BlePhase.idle);

      await timerController().startScan();
      expect(readTimerState().phase, BlePhase.scanning);

      // 70ms + 65ms = 135ms (> 120ms from first scan,
      // < 120ms from second scan).
      await Future<void>.delayed(const Duration(milliseconds: 65));
      expect(readTimerState().phase, BlePhase.scanning);
      expect(fakeService.stopScanCallCount, 1);

      // Wait for the second scan's timer to expire.
      await Future<void>.delayed(const Duration(milliseconds: 110));
      await flushAsync();
      expect(readTimerState().phase, BlePhase.idle);
      expect(fakeService.stopScanCallCount, 2);
    });

    test(
      'cancels auto-stop timer when connect is called from scanning',
      () async {
        await timerController().startScan();
        await Future<void>.delayed(const Duration(milliseconds: 30));

        await timerController().connect('aa:bb');
        expect(readTimerState().phase, BlePhase.connected);
        expect(fakeService.stopScanCallCount, 1);

        await Future<void>.delayed(const Duration(milliseconds: 180));
        await flushAsync();
        expect(readTimerState().phase, BlePhase.connected);
        expect(fakeService.stopScanCallCount, 1);
      },
    );

    test('cancels auto-stop timer on scanStream error', () async {
      await timerController().startScan();
      await Future<void>.delayed(const Duration(milliseconds: 30));

      fakeService.emitScanError(
        const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Stream failed',
        ),
      );
      await flushAsync();
      expect(readTimerState().phase, BlePhase.idle);
      expect(fakeService.stopScanCallCount, 1);

      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();
      expect(fakeService.stopScanCallCount, 1);
    });

    test('cancels auto-stop timer on dispose', () async {
      await timerController().startScan();
      expect(readTimerState().phase, BlePhase.scanning);

      timerContainer.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();

      expect(fakeService.stopScanCallCount, 0);
    });

    test('restarts auto-stop timer when returning to scanning from manual '
        'stopScan failure, pre-connect failure, and recover', () async {
      // 1. Manual stopScan failure restores scanning -> restarts timer.
      await timerController().startScan();
      fakeService
        ..stopScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Manual stop failed',
        )
        ..nativeIsScanning = true;
      await timerController().stopScan();
      expect(readTimerState().phase, BlePhase.scanning);
      expect(fakeService.stopScanCallCount, 1);

      fakeService.stopScanError = null;
      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();
      expect(readTimerState().phase, BlePhase.idle);
      expect(fakeService.stopScanCallCount, 2);

      // 2. Pre-connect failure restores scanning -> restarts timer.
      await timerController().startScan();
      fakeService
        ..initialAvailability = BleAvailabilityState.poweredOff
        ..nativeIsScanning = true;
      await timerController().connect('aa:bb');
      expect(readTimerState().phase, BlePhase.scanning);

      fakeService.initialAvailability = BleAvailabilityState.poweredOn;
      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();
      expect(readTimerState().phase, BlePhase.idle);
      expect(fakeService.stopScanCallCount, 3);

      // 3. recover() restores scanning -> restarts timer.
      await timerController().startScan();
      fakeService
        ..stopScanError = const BleException(
          code: BleErrorCode.scanFailed,
          message: 'Stop failed',
        )
        ..isScanningError = const BleException(
          code: BleErrorCode.unknown,
          message: 'Status failed',
        );
      await timerController().stopScan();
      expect(readTimerState().phase, BlePhase.recoveryRequired);

      fakeService
        ..stopScanError = null
        ..isScanningError = null
        ..nativeIsScanning = true;
      await timerController().recover();
      expect(readTimerState().phase, BlePhase.scanning);

      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();
      expect(readTimerState().phase, BlePhase.idle);
      expect(fakeService.stopScanCallCount, 5);
    });

    test(
      'does not restart auto-stop timer when auto-stop stopScan fails',
      () async {
        await timerController().startScan();
        fakeService
          ..stopScanError = const BleException(
            code: BleErrorCode.scanFailed,
            message: 'Auto stop failed',
          )
          ..nativeIsScanning = true;

        await Future<void>.delayed(const Duration(milliseconds: 180));
        await flushAsync();

        expect(fakeService.stopScanCallCount, 1);
        expect(readTimerState().phase, BlePhase.scanning);
        expect(readTimerState().error?.message, 'Auto stop failed');

        // Wait well beyond another scanDuration: must not loop auto-stop.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await flushAsync();
        expect(fakeService.stopScanCallCount, 1);
        expect(readTimerState().phase, BlePhase.scanning);
      },
    );

    test('follows recoveryRequired and late auto-recovery when auto-stop '
        'stopScan times out', () async {
      await timerController().startScan();
      final stopCompleter = Completer<void>();
      fakeService.stopScanCompleter = stopCompleter;

      await Future<void>.delayed(const Duration(milliseconds: 210));
      await flushAsync();

      expect(fakeService.stopScanCallCount, 1);
      expect(readTimerState().phase, BlePhase.recoveryRequired);
      expect(readTimerState().error?.code, BleErrorCode.operationTimeout);

      stopCompleter.complete();
      await flushAsync();

      expect(readTimerState().phase, BlePhase.idle);
      expect(readTimerState().error?.code, BleErrorCode.operationTimeout);
    });

    test(
      'does not restart auto-stop timer when timed-out auto-stop settles with '
      'failure and restores scanning',
      () async {
        await timerController().startScan();
        final stopCompleter = Completer<void>();
        fakeService
          ..stopScanCompleter = stopCompleter
          ..stopScanError = const BleException(
            code: BleErrorCode.scanFailed,
            message: 'Late auto stop error',
          )
          ..nativeIsScanning = true;

        await Future<void>.delayed(const Duration(milliseconds: 210));
        await flushAsync();
        expect(readTimerState().phase, BlePhase.recoveryRequired);

        stopCompleter.complete();
        await flushAsync();
        expect(readTimerState().phase, BlePhase.scanning);
        expect(fakeService.stopScanCallCount, 1);

        // Must not loop auto-stop after late failure recovery.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await flushAsync();
        expect(fakeService.stopScanCallCount, 1);
        expect(readTimerState().phase, BlePhase.scanning);
      },
    );

    test('does not throw or start timer when listener synchronously disposes '
        'container on entering scanning', () async {
      timerContainer.listen(bleControllerProvider, (_, next) {
        if (next.phase == BlePhase.scanning) {
          timerContainer.dispose();
        }
      });

      await expectLater(timerController().startScan(), completes);
      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();

      expect(fakeService.stopScanCallCount, 0);
    });

    test('does not start stale timer when listener synchronously stops scan on '
        'entering scanning', () async {
      timerContainer.listen(bleControllerProvider, (_, next) {
        if (next.phase == BlePhase.scanning) {
          unawaited(timerController().stopScan());
        }
      });

      await timerController().startScan();
      await flushAsync();

      expect(readTimerState().phase, BlePhase.idle);
      expect(fakeService.stopScanCallCount, 1);

      await Future<void>.delayed(const Duration(milliseconds: 180));
      await flushAsync();
      expect(fakeService.stopScanCallCount, 1);
    });
  });

  group('availability synchronization', () {
    late ProviderSubscription<BleControllerState> controllerSub;

    setUp(() {
      controllerSub = container.listen(bleControllerProvider, (_, _) {});
    });

    tearDown(() {
      controllerSub.close();
    });

    test(
      'scanning transitions immediately to idle on poweredOff without calling '
      'stopScan or isScanning and cancels scan subscription',
      () async {
        await controller().startScan();
        await container.read(bleAvailabilityProvider.future);
        fakeService.emitScanDevice(
          const BleScannedDevice(deviceId: 'aa:bb', name: 'Clock'),
        );
        await flushAsync();
        expect(readState().phase, BlePhase.scanning);
        expect(readState().devices, hasLength(1));

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();

        expect(readState().phase, BlePhase.idle);
        expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
        expect(readState().devices, hasLength(1));
        expect(readState().hasScanned, isTrue);
        expect(fakeService.stopScanCallCount, 0);
        expect(fakeService.isScanningCallCount, 0);

        // Scan subscription must be cancelled.
        fakeService.emitScanDevice(
          const BleScannedDevice(deviceId: 'cc:dd', name: 'Ignored'),
        );
        await flushAsync();
        expect(readState().devices, hasLength(1));
      },
    );

    test(
      'connected transitions immediately to idle on unauthorized with '
      'permissionDenied without calling disconnect or getConnectionState',
      () async {
        await controller().connect('aa:bb');
        await container.read(bleAvailabilityProvider.future);
        expect(readState().phase, BlePhase.connected);
        expect(readState().deviceId, 'aa:bb');

        fakeService.emitAvailability(BleAvailabilityState.unauthorized);
        await flushAsync();

        expect(readState().phase, BlePhase.idle);
        expect(readState().deviceId, isNull);
        expect(readState().error?.code, BleErrorCode.permissionDenied);
        expect(fakeService.disconnectedDeviceIds, isEmpty);
        expect(fakeService.getConnectionStateCallCount, 0);
      },
    );

    test('ignores unknown, AsyncError, AsyncLoading, and changes during '
        'idle / recoveryRequired', () async {
      // 1. idle ignores poweredOff and does not overwrite error.
      await controller().startScan();
      await container.read(bleAvailabilityProvider.future);
      await controller().stopScan();
      expect(readState().phase, BlePhase.idle);
      expect(readState().error, isNull);

      fakeService.emitAvailability(BleAvailabilityState.poweredOff);
      await flushAsync();
      expect(readState().phase, BlePhase.idle);
      expect(readState().error, isNull);

      // 2. scanning ignores unknown and invalidate (AsyncLoading).
      fakeService.emitAvailability(BleAvailabilityState.poweredOn);
      await flushAsync();
      await controller().startScan();
      expect(readState().phase, BlePhase.scanning);

      fakeService.emitAvailability(BleAvailabilityState.unknown);
      await flushAsync();
      expect(readState().phase, BlePhase.scanning);
      expect(readState().error, isNull);

      container.invalidate(bleAvailabilityProvider);
      await container.read(bleAvailabilityProvider.future);
      await flushAsync();
      expect(readState().phase, BlePhase.scanning);
      expect(readState().error, isNull);

      // 3. recoveryRequired ignores poweredOff and preserves existing error.
      final stopCompleter = Completer<void>();
      fakeService.stopScanCompleter = stopCompleter;
      await controller().stopScan();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.operationTimeout);

      fakeService.emitAvailability(BleAvailabilityState.poweredOff);
      await flushAsync();
      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.operationTimeout);

      stopCompleter.complete();
      await flushAsync();
    });

    test(
      'merges poweredOff arriving during startingScan into idle when in-flight '
      'startScan finishes',
      () async {
        await container.read(bleAvailabilityProvider.future);
        final startCompleter = Completer<void>();
        fakeService.startScanCompleter = startCompleter;

        final startFuture = controller().startScan();
        await flushAsync();
        expect(readState().phase, BlePhase.startingScan);

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();
        // Must remain startingScan while _inFlightOp is still running.
        expect(readState().phase, BlePhase.startingScan);

        startCompleter.complete();
        await startFuture;

        expect(readState().phase, BlePhase.idle);
        expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
        expect(fakeService.stopScanCallCount, 0);
        expect(fakeService.isScanningCallCount, 0);
      },
    );

    test(
      'merges poweredOff arriving during connecting into idle when in-flight '
      'connect finishes',
      () async {
        await container.read(bleAvailabilityProvider.future);
        final connectCompleter = Completer<void>();
        fakeService.connectCompleter = connectCompleter;

        final connectFuture = controller().connect('aa:bb');
        await flushAsync();
        expect(readState().phase, BlePhase.connecting);

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();
        expect(readState().phase, BlePhase.connecting);

        connectCompleter.complete();
        await connectFuture;

        expect(readState().phase, BlePhase.idle);
        expect(readState().deviceId, isNull);
        expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
        expect(fakeService.getConnectionStateCallCount, 0);
      },
    );

    test('merges poweredOff arriving during stoppingScan and disconnecting '
        'failure into idle without native status check', () async {
      await container.read(bleAvailabilityProvider.future);

      // stoppingScan + failure + poweredOff -> idle (no isScanning call).
      await controller().startScan();
      final stopCompleter = Completer<void>();
      fakeService
        ..stopScanCompleter = stopCompleter
        ..stopScanError = const BleException(
          code: BleErrorCode.bluetoothUnavailable,
          message: 'BLUETOOTH_NOT_ENABLED',
        );

      final stopFuture = controller().stopScan();
      await flushAsync();
      expect(readState().phase, BlePhase.stoppingScan);

      fakeService.emitAvailability(BleAvailabilityState.poweredOff);
      await flushAsync();
      expect(readState().phase, BlePhase.stoppingScan);

      stopCompleter.complete();
      await stopFuture;

      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
      expect(fakeService.isScanningCallCount, 0);

      // disconnecting + failure + poweredOff -> idle (no getConnectionState).
      fakeService
        ..stopScanCompleter = null
        ..stopScanError = null
        ..emitAvailability(BleAvailabilityState.poweredOn);
      await flushAsync();
      await controller().connect('aa:bb');

      final disconnectCompleter = Completer<void>();
      fakeService
        ..disconnectCompleter = disconnectCompleter
        ..disconnectError = const BleException(
          code: BleErrorCode.bluetoothUnavailable,
          message: 'BLUETOOTH_NOT_ENABLED',
        );

      final disconnectFuture = controller().disconnect();
      await flushAsync();
      expect(readState().phase, BlePhase.disconnecting);

      fakeService.emitAvailability(BleAvailabilityState.poweredOff);
      await flushAsync();
      expect(readState().phase, BlePhase.disconnecting);

      disconnectCompleter.complete();
      await disconnectFuture;

      expect(readState().phase, BlePhase.idle);
      expect(readState().deviceId, isNull);
      expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
      expect(fakeService.getConnectionStateCallCount, 0);
    });

    test('keeps recoveryRequired when in-flight operation times out after '
        'poweredOff', () async {
      await container.read(bleAvailabilityProvider.future);
      final connectCompleter = Completer<void>();
      fakeService.connectCompleter = connectCompleter;

      final connectFuture = controller().connect('aa:bb');
      await flushAsync();
      fakeService.emitAvailability(BleAvailabilityState.poweredOff);
      await connectFuture;

      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);

      connectCompleter.complete();
      await flushAsync();
    });

    test(
      'allows startScan and connect again after Bluetooth returns to poweredOn',
      () async {
        await controller().connect('aa:bb');
        await container.read(bleAvailabilityProvider.future);

        fakeService
          ..initialAvailability = BleAvailabilityState.poweredOff
          ..emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();
        expect(readState().phase, BlePhase.idle);

        fakeService
          ..initialAvailability = BleAvailabilityState.poweredOn
          ..emitAvailability(BleAvailabilityState.poweredOn);
        await flushAsync();

        final scanDecision = await controller().startScan();
        expect(scanDecision.isAllowed, isTrue);
        expect(readState().phase, BlePhase.scanning);

        final connectDecision = await controller().connect('cc:dd');
        expect(connectDecision.isAllowed, isTrue);
        expect(readState().phase, BlePhase.connected);
        expect(readState().deviceId, 'cc:dd');
      },
    );

    test('maps unauthorized in startScan and connect pre-checks to '
        'permissionDenied', () async {
      fakeService.initialAvailability = BleAvailabilityState.unauthorized;

      await controller().startScan();
      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.permissionDenied);

      await controller().connect('aa:bb');
      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.permissionDenied);
    });

    test(
      'merges poweredOff arriving while disconnect awaits getConnectionState '
      'into idle instead of recoveryRequired',
      () async {
        await container.read(bleAvailabilityProvider.future);
        await controller().connect('aa:bb');

        // Case 1: disconnect succeeded, then getConnectionState fails during
        // Bluetooth OFF -> idle with clearError: true and deviceId: null.
        final statusCompleter = Completer<void>();
        fakeService
          ..getConnectionStateCompleter = statusCompleter
          ..getConnectionStateError = const BleException(
            code: BleErrorCode.bluetoothUnavailable,
            message: 'Status check failed',
          );

        final disconnectFuture = controller().disconnect();
        await flushAsync();
        expect(readState().phase, BlePhase.disconnecting);

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();
        expect(readState().phase, BlePhase.disconnecting);

        statusCompleter.complete();
        await disconnectFuture;

        expect(readState().phase, BlePhase.idle);
        expect(readState().deviceId, isNull);
        expect(readState().error, isNull);

        // Case 2: disconnect failed, then getConnectionState fails during
        // Bluetooth OFF -> idle with availabilityError and deviceId: null.
        fakeService
          ..getConnectionStateCompleter = null
          ..getConnectionStateError = null
          ..emitAvailability(BleAvailabilityState.poweredOn);
        await flushAsync();
        await controller().connect('cc:dd');

        final statusCompleter2 = Completer<void>();
        fakeService
          ..disconnectError = const BleException(
            code: BleErrorCode.unknown,
            message: 'Disconnect failed',
          )
          ..getConnectionStateCompleter = statusCompleter2
          ..getConnectionStateError = const BleException(
            code: BleErrorCode.unknown,
            message: 'Status check failed',
          );

        final disconnectFuture2 = controller().disconnect();
        await flushAsync();
        expect(readState().phase, BlePhase.disconnecting);

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();

        statusCompleter2.complete();
        await disconnectFuture2;

        expect(readState().phase, BlePhase.idle);
        expect(readState().deviceId, isNull);
        expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
      },
    );

    test(
      'merges poweredOff arriving while stopScan failure reconciliation awaits '
      'isScanning into idle',
      () async {
        await container.read(bleAvailabilityProvider.future);
        await controller().startScan();

        final isScanningCompleter = Completer<void>();
        fakeService
          ..stopScanError = const BleException(
            code: BleErrorCode.scanFailed,
            message: 'Stop failed',
          )
          ..isScanningCompleter = isScanningCompleter
          ..nativeIsScanning = true;

        final stopFuture = controller().stopScan();
        await flushAsync();
        expect(readState().phase, BlePhase.stoppingScan);

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();

        isScanningCompleter.complete();
        await stopFuture;

        expect(readState().phase, BlePhase.idle);
        expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
      },
    );

    test(
      'merges poweredOff arriving while connect failure reconciliation awaits '
      'getConnectionState into idle',
      () async {
        await container.read(bleAvailabilityProvider.future);

        final statusCompleter = Completer<void>();
        fakeService
          ..connectError = const BleException(
            code: BleErrorCode.connectionFailed,
            message: 'Connect failed',
          )
          ..getConnectionStateCompleter = statusCompleter
          ..getConnectionStateError = const BleException(
            code: BleErrorCode.unknown,
            message: 'Status check failed',
          );

        final connectFuture = controller().connect('aa:bb');
        await flushAsync();
        expect(readState().phase, BlePhase.connecting);

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();

        statusCompleter.complete();
        await connectFuture;

        expect(readState().phase, BlePhase.idle);
        expect(readState().deviceId, isNull);
        expect(readState().error?.code, BleErrorCode.bluetoothUnavailable);
      },
    );

    test(
      'auto-recovers errored bleAvailabilityProvider on startScan and connect '
      'so subsequent poweredOff transitions to idle',
      () async {
        // 1. Force initial bleAvailabilityProvider fetch to time out.
        final hungCompleter = Completer<void>();
        fakeService.getAvailabilityStateCompleter = hungCompleter;

        final errorContainer = ProviderContainer(
          overrides: [
            bleServiceProvider.overrideWithValue(fakeService),
            bleTimeoutsProvider.overrideWithValue(shortTimeouts),
          ],
        );
        addTearDown(errorContainer.dispose);

        final sub = errorContainer.listen(bleControllerProvider, (_, _) {});
        addTearDown(sub.close);

        await expectLater(
          errorContainer.read(bleAvailabilityProvider.future),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );
        expect(errorContainer.read(bleAvailabilityProvider).hasError, isTrue);

        // 2. startScan succeeds -> invalidates and recovers availability
        // observer -> subsequent poweredOff moves scanning to idle.
        fakeService.getAvailabilityStateCompleter = null;
        await errorContainer.read(bleControllerProvider.notifier).startScan();
        expect(
          errorContainer.read(bleControllerProvider).phase,
          BlePhase.scanning,
        );
        await errorContainer.read(bleAvailabilityProvider.future);
        await flushAsync();

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();
        expect(errorContainer.read(bleControllerProvider).phase, BlePhase.idle);
        expect(
          errorContainer.read(bleControllerProvider).error?.code,
          BleErrorCode.bluetoothUnavailable,
        );

        // 3. Force AsyncError again, then verify connect auto-recovers observer
        // and subsequent poweredOff moves connected to idle.
        final hungCompleter2 = Completer<void>();
        fakeService.getAvailabilityStateCompleter = hungCompleter2;
        errorContainer.invalidate(bleAvailabilityProvider);
        await expectLater(
          errorContainer.read(bleAvailabilityProvider.future),
          throwsA(isA<BleException>()),
        );
        expect(errorContainer.read(bleAvailabilityProvider).hasError, isTrue);

        fakeService.getAvailabilityStateCompleter = null;
        await errorContainer
            .read(bleControllerProvider.notifier)
            .connect('aa:bb');
        expect(
          errorContainer.read(bleControllerProvider).phase,
          BlePhase.connected,
        );
        await errorContainer.read(bleAvailabilityProvider.future);
        await flushAsync();

        fakeService.emitAvailability(BleAvailabilityState.poweredOff);
        await flushAsync();
        expect(errorContainer.read(bleControllerProvider).phase, BlePhase.idle);
        expect(errorContainer.read(bleControllerProvider).deviceId, isNull);
        expect(
          errorContainer.read(bleControllerProvider).error?.code,
          BleErrorCode.bluetoothUnavailable,
        );
      },
    );
  });
}
