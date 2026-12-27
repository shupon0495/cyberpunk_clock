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
import 'package:cyberpunk_clock/providers/ble/state/ble_controller_provider.dart';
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
    expect(fakeService.lastStartScanTimeout, shortTimeouts.startScan);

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
    'synchronously rejects rapid double taps without queueing or overwriting '
    'existing error',
    () async {
      final permCompleter = Completer<void>();
      fakeService.ensurePermissionsCompleter = permCompleter;

      // Record an initial error via a failed startScan first.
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

      // Now pause inside startingScan via connect or startScan — startScan
      // clears error when accepted, so test rejection preservation via
      // recoveryRequired and busy states.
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
    // Wait longer than shortTimeouts (30ms).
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
    'startScan failure/timeout reconciles with isScanning and cleans up once',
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

      // Case 2: timeout, isScanning true -> 1x stopScan -> isScanning false.
      final neverComplete = Completer<void>();
      addTearDown(neverComplete.complete);
      fakeService
        ..startScanError = null
        ..startScanCompleter = neverComplete
        ..isScanningResults.addAll([true, false]);
      await controller().startScan();
      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
      expect(fakeService.stopScanCallCount, 1);

      // Case 3: isScanning still true after cleanup -> recoveryRequired.
      fakeService
        ..startScanCompleter = null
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
    'stopScan failure goes to idle if native scan already stopped',
    () async {
      await controller().startScan();
      fakeService
        ..stopScanError = const BleException(
          code: BleErrorCode.operationTimeout,
          message: 'Stop timeout',
        )
        ..nativeIsScanning = false;

      await controller().stopScan();

      expect(readState().phase, BlePhase.idle);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
    },
  );

  test(
    'stopScan failure goes to recoveryRequired if isScanning throws',
    () async {
      await controller().startScan();
      fakeService
        ..stopScanError = const BleException(
          code: BleErrorCode.operationTimeout,
          message: 'Stop timeout',
        )
        ..isScanningError = const BleException(
          code: BleErrorCode.unknown,
          message: 'Query failed',
        );

      await controller().stopScan();

      expect(readState().phase, BlePhase.recoveryRequired);
      expect(readState().error?.code, BleErrorCode.operationTimeout);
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

    // Also allowed while connected without disconnecting.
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

      // Scan stream restored.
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
        code: BleErrorCode.operationTimeout,
        message: 'Stop timeout',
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

  test('connect timeout reconciles with native connection state', () async {
    // Case 1: native state is already connected -> sync success.
    final neverComplete = Completer<void>();
    addTearDown(neverComplete.complete);
    fakeService
      ..connectCompleter = neverComplete
      ..getConnectionStateResults.add(BleNativeConnectionState.connected);

    await controller().connect('aa:bb');
    expect(readState().phase, BlePhase.connected);
    expect(readState().deviceId, 'aa:bb');
    expect(readState().error, isNull);

    // Verify monitoring is active after synced success.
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

    // Case 2: native state is connecting -> 1x disconnect -> disconnected
    // -> idle.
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
    expect(readState().error?.code, BleErrorCode.connectionTimeout);

    // Case 3: native state stays connecting -> recoveryRequired.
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
    expect(readState().error?.code, BleErrorCode.connectionTimeout);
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

      // Restored monitoring still receives OS disconnect.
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
    'recover prevents concurrent double execution and reconciles states',
    () async {
      // Enter recoveryRequired with deviceId aa:bb.
      await controller().connect('aa:bb');
      fakeService.getConnectionStateError = const BleException(
        code: BleErrorCode.operationTimeout,
        message: 'Status error',
      );
      await controller().disconnect();
      expect(readState().phase, BlePhase.recoveryRequired);

      // Pause recover inside isScanning and test concurrent rejection.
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

      // Connection stream is restored.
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

    // If native scan remains active after stream error -> recoveryRequired.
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

  test(
    'OS disconnect during connecting is not overwritten by late connect',
    () async {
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
      expect(readState().phase, BlePhase.idle);

      connectCompleter.complete();
      await connectFuture;

      expect(readState().phase, BlePhase.idle);
      expect(readState().deviceId, isNull);
      expect(readState().error?.message, 'Dropped mid-connect');
    },
  );

  test(
    'disposing container mid-operation finishes safely without throwing',
    () async {
      final permCompleter = Completer<void>();
      fakeService.ensurePermissionsCompleter = permCompleter;

      final startFuture = controller().startScan();
      await Future<void>.delayed(Duration.zero);

      container.dispose();
      permCompleter.complete();

      await expectLater(startFuture, completes);
    },
  );
}
