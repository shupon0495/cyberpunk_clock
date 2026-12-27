import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_controller_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_native_connection_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/models/ble/ble_transition.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_controller_provider.g.dart';

@Riverpod(keepAlive: true)
class BleController extends _$BleController {
  StreamSubscription<BleScannedDevice>? _scanSubscription;
  StreamSubscription<BleConnectionEvent>? _connectionSubscription;
  int _operationId = 0;
  bool _isRecovering = false;

  @override
  BleControllerState build() {
    ref.onDispose(() {
      _operationId++;
      _isRecovering = false;
      unawaited(_scanSubscription?.cancel());
      _scanSubscription = null;
      unawaited(_connectionSubscription?.cancel());
      _connectionSubscription = null;
    });
    return const BleControllerState();
  }

  BleActionDecision clearScannedDevices() {
    final decision = evaluateBleTransition(
      state: state,
      action: BleUserAction.clearScannedDevices,
    );
    if (!decision.isAllowed) {
      return decision;
    }

    state = state.copyWith(
      devices: const [],
      hasScanned: false,
      clearError: true,
    );
    return decision;
  }

  Future<BleActionDecision> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
  }) async {
    final decision = evaluateBleTransition(
      state: state,
      action: BleUserAction.startScan,
    );
    if (!decision.isAllowed) {
      return decision;
    }

    final opId = ++_operationId;
    state = state.copyWith(
      phase: BlePhase.startingScan,
      devices: const [],
      clearError: true,
    );

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    try {
      await bleService.ensurePermissions();
    } on Object catch (error) {
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.idle,
          error: _toBleException(error),
        );
      }
      return decision;
    }
    if (!_canContinue(opId)) return decision;

    BleAvailabilityState availability;
    try {
      availability = await bleService.getAvailabilityState(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (error) {
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.idle,
          error: _toBleException(error),
        );
      }
      return decision;
    }
    if (!_canContinue(opId)) return decision;

    if (availability != BleAvailabilityState.poweredOn) {
      state = state.copyWith(
        phase: BlePhase.idle,
        error: BleException(
          code: BleErrorCode.bluetoothUnavailable,
          message: 'Bluetooth is not powered on (${availability.name}).',
        ),
      );
      return decision;
    }

    await _cancelScanSubscription();
    if (!_canContinue(opId)) return decision;

    _subscribeScanStream(opId);

    try {
      await bleService.startScan(
        serviceUuids: serviceUuids,
        skipDuplicates: skipDuplicates,
        timeout: timeouts.startScan,
      );
    } on Object catch (error) {
      await _reconcileAfterStartScanFailure(opId, _toBleException(error));
      return decision;
    }

    if (!_canContinue(opId)) return decision;

    state = state.copyWith(
      phase: BlePhase.scanning,
      hasScanned: true,
      clearError: true,
    );
    return decision;
  }

  Future<BleActionDecision> stopScan() async {
    final decision = evaluateBleTransition(
      state: state,
      action: BleUserAction.stopScan,
    );
    if (!decision.isAllowed) {
      return decision;
    }

    final opId = ++_operationId;
    state = state.copyWith(phase: BlePhase.stoppingScan, clearError: true);

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    await _cancelScanSubscription();
    if (!_canContinue(opId)) return decision;

    try {
      await bleService.stopScan(timeout: timeouts.stopScan);
    } on Object catch (error) {
      await _reconcileAfterStopScanFailure(opId, _toBleException(error));
      return decision;
    }

    if (!_canContinue(opId)) return decision;

    state = state.copyWith(phase: BlePhase.idle, clearError: true);
    return decision;
  }

  Future<BleActionDecision> connect(String deviceId) async {
    final decision = evaluateBleTransition(
      state: state,
      action: BleUserAction.connect,
      deviceId: deviceId,
    );
    if (!decision.isAllowed) {
      return decision;
    }

    final normalizedId = _normalizeDeviceId(deviceId);
    final wasScanning = state.phase == BlePhase.scanning;
    final opId = ++_operationId;
    state = state.copyWith(
      phase: BlePhase.connecting,
      deviceId: normalizedId,
      clearError: true,
    );

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    try {
      await bleService.ensurePermissions();
    } on Object catch (error) {
      await _handlePreConnectFailure(opId, wasScanning, _toBleException(error));
      return decision;
    }
    if (!_canContinue(opId)) return decision;

    BleAvailabilityState availability;
    try {
      availability = await bleService.getAvailabilityState(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (error) {
      await _handlePreConnectFailure(opId, wasScanning, _toBleException(error));
      return decision;
    }
    if (!_canContinue(opId)) return decision;

    if (availability != BleAvailabilityState.poweredOn) {
      await _handlePreConnectFailure(
        opId,
        wasScanning,
        BleException(
          code: BleErrorCode.bluetoothUnavailable,
          message: 'Bluetooth is not powered on (${availability.name}).',
        ),
      );
      return decision;
    }

    if (wasScanning) {
      await _cancelScanSubscription();
      if (!_canContinue(opId)) return decision;

      try {
        await bleService.stopScan(timeout: timeouts.stopScan);
      } on Object catch (error) {
        await _handlePreConnectFailure(opId, true, _toBleException(error));
        return decision;
      }
      if (!_canContinue(opId)) return decision;
    }

    await _cancelConnectionSubscription();
    if (!_canContinue(opId)) return decision;

    _subscribeConnectionChanges(normalizedId, opId);

    try {
      await bleService.connect(normalizedId, timeout: timeouts.connect);
    } on Object catch (error) {
      await _reconcileAfterConnectFailure(
        opId,
        normalizedId,
        _toBleException(error),
      );
      return decision;
    }

    if (!_canContinue(opId)) return decision;

    state = state.copyWith(
      phase: BlePhase.connected,
      deviceId: normalizedId,
      clearError: true,
    );
    return decision;
  }

  Future<BleActionDecision> disconnect() async {
    final decision = evaluateBleTransition(
      state: state,
      action: BleUserAction.disconnect,
    );
    if (!decision.isAllowed) {
      return decision;
    }

    final targetId = state.deviceId;
    if (targetId == null) {
      return const BleActionDecision.noOp();
    }

    final opId = ++_operationId;
    state = state.copyWith(phase: BlePhase.disconnecting, clearError: true);

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    await _cancelConnectionSubscription();
    if (!_canContinue(opId)) return decision;

    BleException? disconnectError;
    try {
      await bleService.disconnect(targetId, timeout: timeouts.disconnect);
    } on Object catch (error) {
      disconnectError = _toBleException(error);
    }
    if (!_canContinue(opId)) return decision;

    BleNativeConnectionState nativeState;
    try {
      nativeState = await bleService.getConnectionState(
        targetId,
        timeout: timeouts.statusCheck,
      );
    } on Object catch (error) {
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: targetId,
          error: disconnectError ?? _toBleException(error),
        );
      }
      return decision;
    }
    if (!_canContinue(opId)) return decision;

    switch (nativeState) {
      case BleNativeConnectionState.disconnected:
        state = state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: true,
          clearError: true,
        );
      case BleNativeConnectionState.connected:
        _subscribeConnectionChanges(targetId, opId);
        state = state.copyWith(
          phase: BlePhase.connected,
          deviceId: targetId,
          error:
              disconnectError ??
              const BleException(
                code: BleErrorCode.unknown,
                message: 'Device is still connected after disconnect attempt.',
              ),
        );
      case BleNativeConnectionState.connecting:
      case BleNativeConnectionState.disconnecting:
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: targetId,
          error:
              disconnectError ??
              const BleException(
                code: BleErrorCode.unknown,
                message:
                    'Device connection state is still transitioning after '
                    'disconnect.',
              ),
        );
    }

    return decision;
  }

  Future<BleActionDecision> recover() async {
    final decision = evaluateBleTransition(
      state: state,
      action: BleUserAction.recover,
    );
    if (!decision.isAllowed) {
      return decision;
    }
    if (_isRecovering) {
      return const BleActionDecision.rejected(BleRejectionReason.busy);
    }

    _isRecovering = true;
    final opId = ++_operationId;
    final targetDeviceId = state.deviceId;
    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    try {
      await _cancelScanSubscription();
      await _cancelConnectionSubscription();
      if (!_canContinue(opId)) return decision;

      bool nativeScanning;
      try {
        nativeScanning = await bleService.isScanning(
          timeout: timeouts.statusCheck,
        );
      } on Object catch (error) {
        if (_canContinue(opId)) {
          state = state.copyWith(
            phase: BlePhase.recoveryRequired,
            error: _toBleException(error),
          );
        }
        return decision;
      }
      if (!_canContinue(opId)) return decision;

      var nativeConnection = BleNativeConnectionState.disconnected;
      if (targetDeviceId != null) {
        try {
          nativeConnection = await bleService.getConnectionState(
            targetDeviceId,
            timeout: timeouts.statusCheck,
          );
        } on Object catch (error) {
          if (_canContinue(opId)) {
            state = state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: _toBleException(error),
            );
          }
          return decision;
        }
        if (!_canContinue(opId)) return decision;

        if (nativeConnection == BleNativeConnectionState.connecting ||
            nativeConnection == BleNativeConnectionState.disconnecting) {
          try {
            await bleService.disconnect(
              targetDeviceId,
              timeout: timeouts.disconnect,
            );
          } on Object catch (_) {}
          if (!_canContinue(opId)) return decision;

          try {
            nativeConnection = await bleService.getConnectionState(
              targetDeviceId,
              timeout: timeouts.statusCheck,
            );
          } on Object catch (error) {
            if (_canContinue(opId)) {
              state = state.copyWith(
                phase: BlePhase.recoveryRequired,
                error: _toBleException(error),
              );
            }
            return decision;
          }
          if (!_canContinue(opId)) return decision;

          if (nativeConnection == BleNativeConnectionState.connecting ||
              nativeConnection == BleNativeConnectionState.disconnecting) {
            state = state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: const BleException(
                code: BleErrorCode.unknown,
                message: 'Device remained in a transitional connection state.',
              ),
            );
            return decision;
          }
        }
      }

      if (nativeConnection == BleNativeConnectionState.connected &&
          nativeScanning) {
        try {
          await bleService.stopScan(timeout: timeouts.stopScan);
        } on Object catch (_) {}
        if (!_canContinue(opId)) return decision;

        try {
          nativeScanning = await bleService.isScanning(
            timeout: timeouts.statusCheck,
          );
        } on Object catch (error) {
          if (_canContinue(opId)) {
            state = state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: _toBleException(error),
            );
          }
          return decision;
        }
        if (!_canContinue(opId)) return decision;

        if (nativeScanning) {
          state = state.copyWith(
            phase: BlePhase.recoveryRequired,
            error: const BleException(
              code: BleErrorCode.scanFailed,
              message: 'Failed to stop scan while device is connected.',
            ),
          );
          return decision;
        }
      }

      if (nativeConnection == BleNativeConnectionState.connected &&
          targetDeviceId != null) {
        _subscribeConnectionChanges(targetDeviceId, opId);
        state = state.copyWith(
          phase: BlePhase.connected,
          deviceId: targetDeviceId,
          clearError: true,
        );
      } else if (nativeScanning) {
        _subscribeScanStream(opId);
        state = state.copyWith(
          phase: BlePhase.scanning,
          clearDeviceId: true,
          clearError: true,
        );
      } else {
        state = state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: true,
          clearError: true,
        );
      }

      return decision;
    } finally {
      _isRecovering = false;
    }
  }

  Future<void> _reconcileAfterStartScanFailure(
    int opId,
    BleException startError,
  ) async {
    await _cancelScanSubscription();
    if (!_canContinue(opId)) return;

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          error: startError,
        );
      }
      return;
    }
    if (!_canContinue(opId)) return;

    if (!nativeScanning) {
      state = state.copyWith(phase: BlePhase.idle, error: startError);
      return;
    }

    try {
      await bleService.stopScan(timeout: timeouts.stopScan);
    } on Object catch (_) {}
    if (!_canContinue(opId)) return;

    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          error: startError,
        );
      }
      return;
    }
    if (!_canContinue(opId)) return;

    state = state.copyWith(
      phase: nativeScanning ? BlePhase.recoveryRequired : BlePhase.idle,
      error: startError,
    );
  }

  Future<void> _reconcileAfterStopScanFailure(
    int opId,
    BleException stopError,
  ) async {
    if (!_canContinue(opId)) return;

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          error: stopError,
        );
      }
      return;
    }
    if (!_canContinue(opId)) return;

    if (nativeScanning) {
      _subscribeScanStream(opId);
      state = state.copyWith(phase: BlePhase.scanning, error: stopError);
    } else {
      state = state.copyWith(phase: BlePhase.idle, error: stopError);
    }
  }

  Future<void> _handlePreConnectFailure(
    int opId,
    bool wasScanning,
    BleException error,
  ) async {
    if (!_canContinue(opId)) return;

    if (!wasScanning) {
      state = state.copyWith(
        phase: BlePhase.idle,
        clearDeviceId: true,
        error: error,
      );
      return;
    }

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      await _cancelScanSubscription();
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          clearDeviceId: true,
          error: error,
        );
      }
      return;
    }
    if (!_canContinue(opId)) return;

    await _cancelScanSubscription();
    if (!_canContinue(opId)) return;

    if (nativeScanning) {
      _subscribeScanStream(opId);
      state = state.copyWith(
        phase: BlePhase.scanning,
        clearDeviceId: true,
        error: error,
      );
    } else {
      state = state.copyWith(
        phase: BlePhase.idle,
        clearDeviceId: true,
        error: error,
      );
    }
  }

  Future<void> _reconcileAfterConnectFailure(
    int opId,
    String deviceId,
    BleException connectError,
  ) async {
    if (!_canContinue(opId)) return;

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    BleNativeConnectionState nativeState;
    try {
      nativeState = await bleService.getConnectionState(
        deviceId,
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      await _cancelConnectionSubscription();
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: deviceId,
          error: connectError,
        );
      }
      return;
    }
    if (!_canContinue(opId)) return;

    switch (nativeState) {
      case BleNativeConnectionState.connected:
        state = state.copyWith(
          phase: BlePhase.connected,
          deviceId: deviceId,
          clearError: true,
        );
      case BleNativeConnectionState.disconnected:
        await _cancelConnectionSubscription();
        if (!_canContinue(opId)) return;
        state = state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: true,
          error: connectError,
        );
      case BleNativeConnectionState.connecting:
      case BleNativeConnectionState.disconnecting:
        await _cancelConnectionSubscription();
        if (!_canContinue(opId)) return;

        try {
          await bleService.disconnect(deviceId, timeout: timeouts.disconnect);
        } on Object catch (_) {}
        if (!_canContinue(opId)) return;

        try {
          nativeState = await bleService.getConnectionState(
            deviceId,
            timeout: timeouts.statusCheck,
          );
        } on Object catch (_) {
          if (_canContinue(opId)) {
            state = state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: deviceId,
              error: connectError,
            );
          }
          return;
        }
        if (!_canContinue(opId)) return;

        if (nativeState == BleNativeConnectionState.disconnected) {
          state = state.copyWith(
            phase: BlePhase.idle,
            clearDeviceId: true,
            error: connectError,
          );
        } else {
          state = state.copyWith(
            phase: BlePhase.recoveryRequired,
            deviceId: deviceId,
            error: connectError,
          );
        }
    }
  }

  void _subscribeScanStream(int opId) {
    final bleService = ref.read(bleServiceProvider);
    _scanSubscription = bleService.scanStream.listen(
      (device) => _onScanDevice(device, opId),
      onError: (Object error) => _onScanError(error, opId),
    );
  }

  void _onScanDevice(BleScannedDevice device, int opId) {
    if (!_canContinue(opId) || state.phase != BlePhase.scanning) return;

    final normalizedDeviceId = _normalizeDeviceId(device.deviceId);
    final updated = List<BleScannedDevice>.of(state.devices);
    final index = updated.indexWhere(
      (d) => _normalizeDeviceId(d.deviceId) == normalizedDeviceId,
    );
    if (index >= 0) {
      updated[index] = device;
    } else {
      updated.add(device);
    }

    state = state.copyWith(
      devices: List<BleScannedDevice>.unmodifiable(updated),
    );
  }

  void _onScanError(Object error, int opId) {
    if (!_canContinue(opId) || state.phase != BlePhase.scanning) return;

    final errorOpId = ++_operationId;
    final bleError = _toBleException(error);
    unawaited(_cancelScanSubscription());
    state = state.copyWith(phase: BlePhase.stoppingScan, error: bleError);
    unawaited(_stopScanAfterStreamError(errorOpId, bleError));
  }

  Future<void> _stopScanAfterStreamError(
    int opId,
    BleException bleError,
  ) async {
    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    try {
      await bleService.stopScan(timeout: timeouts.stopScan);
    } on Object catch (_) {}
    if (!_canContinue(opId)) return;

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (_canContinue(opId)) {
        state = state.copyWith(
          phase: BlePhase.recoveryRequired,
          error: bleError,
        );
      }
      return;
    }
    if (!_canContinue(opId)) return;

    state = state.copyWith(
      phase: nativeScanning ? BlePhase.recoveryRequired : BlePhase.idle,
      error: bleError,
    );
  }

  void _subscribeConnectionChanges(String deviceId, int opId) {
    final bleService = ref.read(bleServiceProvider);
    _connectionSubscription = bleService
        .connectionChangeStream(deviceId)
        .listen(
          (event) => _onConnectionChange(event, opId),
          onError: (Object error) => _onConnectionError(error, opId),
        );
  }

  void _onConnectionChange(BleConnectionEvent event, int opId) {
    if (!_canContinue(opId)) return;
    if (state.phase != BlePhase.connected &&
        state.phase != BlePhase.connecting) {
      return;
    }

    final currentId = state.deviceId;
    if (currentId == null ||
        _normalizeDeviceId(currentId) != _normalizeDeviceId(event.deviceId)) {
      return;
    }

    if (event.isConnected) {
      return;
    }

    _operationId++;
    unawaited(_cancelConnectionSubscription());
    state = state.copyWith(
      phase: BlePhase.idle,
      clearDeviceId: true,
      error: BleException(
        code: event.errorCode ?? BleErrorCode.deviceDisconnected,
        message: event.errorMessage ?? '',
      ),
    );
  }

  void _onConnectionError(Object error, int opId) {
    if (!_canContinue(opId)) return;
    if (state.phase != BlePhase.connected &&
        state.phase != BlePhase.connecting) {
      return;
    }

    state = state.copyWith(error: _toBleException(error));
  }

  Future<void> _cancelScanSubscription() async {
    final sub = _scanSubscription;
    _scanSubscription = null;
    if (sub != null) {
      await sub.cancel();
    }
  }

  Future<void> _cancelConnectionSubscription() async {
    final sub = _connectionSubscription;
    _connectionSubscription = null;
    if (sub != null) {
      await sub.cancel();
    }
  }

  bool _canContinue(int opId) => ref.mounted && _operationId == opId;

  String _normalizeDeviceId(String deviceId) => deviceId.trim().toLowerCase();

  BleException _toBleException(Object error) {
    if (error is BleException) {
      return error;
    }
    return BleException(code: BleErrorCode.unknown, message: error.toString());
  }
}
