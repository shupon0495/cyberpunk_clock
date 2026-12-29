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
import 'package:cyberpunk_clock/providers/ble/state/core/ble_availability_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_controller_provider.g.dart';

enum _NativeOpKind { startScan, stopScan, connect, disconnect }

enum _NativeOpOutcome { succeeded, failed, timedOut }

class _NativeOpResult {
  const new succeeded() : outcome = _NativeOpOutcome.succeeded, error = null;

  const new failed(BleException this.error) : outcome = _NativeOpOutcome.failed;

  const new timedOut(BleException this.error)
    : outcome = _NativeOpOutcome.timedOut;

  final _NativeOpOutcome outcome;
  final BleException? error;
}

class _InFlightNativeOp {
  new({
    required this.kind,
    required this.opId,
    this.deviceId,
    this.isAutoStop = false,
  });

  final _NativeOpKind kind;
  final int opId;
  final String? deviceId;
  final bool isAutoStop;
  Timer? timer;
  late final Future<void> settledFuture;
  bool settled = false;
  bool succeeded = false;
  BleException? error;
  BleException? timedOutError;
  void Function()? onDisposeCancel;
}

@Riverpod(keepAlive: true)
class BleController extends _$BleController {
  StreamSubscription<BleScannedDevice>? _scanSubscription;
  StreamSubscription<BleConnectionEvent>? _connectionSubscription;
  _InFlightNativeOp? _inFlightOp;
  Timer? _scanDurationTimer;
  final List<BleScannedDevice> _pendingScanDevices = [];
  BleException? _pendingScanError; // OS側のBluetooth APIを読んだ後にエラーが来るパターンを補足する
  BleException? _pendingConnectDisconnectError; //
  BleException? _pendingAvailabilityError;
  int _operationId = 0; // 非同期処理が最新の動作を上書きしないための識別ID
  bool _isRecovering = false;

  @override
  BleControllerState build() {
    ref.listen<AsyncValue<BleAvailabilityState>>(
      bleAvailabilityProvider,
      (_, next) => _onAvailabilityChanged(next),
    );
    ref.onDispose(() {
      _operationId++;
      _isRecovering = false;
      _cancelScanDurationTimer();
      final inFlight = _inFlightOp;
      _inFlightOp = null;
      inFlight?.timer?.cancel();
      inFlight?.onDisposeCancel?.call();
      _pendingScanDevices.clear();
      _pendingScanError = null;
      _pendingConnectDisconnectError = null;
      _pendingAvailabilityError = null;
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

    _setState(
      state.copyWith(devices: const [], hasScanned: false, clearError: true),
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
    _pendingScanDevices.clear();
    _pendingScanError = null;
    _pendingAvailabilityError = null;
    _setState(
      state.copyWith(
        phase: BlePhase.startingScan,
        devices: const [],
        clearError: true,
      ),
    );

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    try {
      await bleService.ensurePermissions();
    } on Object catch (error) {
      if (_canContinue(opId)) {
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            error: _takePendingAvailabilityError() ?? _toBleException(error),
          ),
        );
      }
      return decision;
    }
    if (!_canContinue(opId)) return decision;

    final postPermAvailabilityError = _takePendingAvailabilityError();
    if (postPermAvailabilityError != null) {
      _setState(
        state.copyWith(phase: BlePhase.idle, error: postPermAvailabilityError),
      );
      return decision;
    }

    BleAvailabilityState availability;
    try {
      availability = await bleService.getAvailabilityState(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (error) {
      if (_canContinue(opId)) {
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            error: _takePendingAvailabilityError() ?? _toBleException(error),
          ),
        );
      }
      return decision;
    }
    if (!_canContinue(opId)) return decision;
    if (ref.read(bleAvailabilityProvider).hasError) {
      ref.invalidate(bleAvailabilityProvider);
    }

    final postCheckAvailabilityError = _takePendingAvailabilityError();
    if (postCheckAvailabilityError != null) {
      _setState(
        state.copyWith(phase: BlePhase.idle, error: postCheckAvailabilityError),
      );
      return decision;
    }

    if (availability != BleAvailabilityState.poweredOn) {
      _setState(
        state.copyWith(
          phase: BlePhase.idle,
          error: _availabilityException(availability),
        ),
      );
      return decision;
    }

    await _cancelScanSubscription();
    if (!_canContinue(opId)) return decision;

    final preStartAvailabilityError = _takePendingAvailabilityError();
    if (preStartAvailabilityError != null) {
      _setState(
        state.copyWith(phase: BlePhase.idle, error: preStartAvailabilityError),
      );
      return decision;
    }

    _subscribeScanStream(opId);

    final result = await _runNativeOp(
      kind: _NativeOpKind.startScan,
      opId: opId,
      action: () => bleService.startScan(
        serviceUuids: serviceUuids,
        skipDuplicates: skipDuplicates,
      ),
      timeout: timeouts.startScan,
    );
    if (!_canContinue(opId)) return decision;

    switch (result.outcome) {
      case _NativeOpOutcome.timedOut:
        final error =
            _takePendingAvailabilityError() ??
            _pendingScanError ??
            result.error!;
        _pendingScanError = null;
        _pendingScanDevices.clear();
        await _cancelScanSubscription();
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(phase: BlePhase.recoveryRequired, error: error),
          );
        }
        return decision;
      case _NativeOpOutcome.failed:
        final availabilityError = _takePendingAvailabilityError();
        final error = _pendingScanError ?? result.error!;
        _pendingScanError = null;
        _pendingScanDevices.clear();
        if (availabilityError != null) {
          await _cancelScanSubscription();
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(phase: BlePhase.idle, error: availabilityError),
            );
          }
          return decision;
        }
        await _reconcileAfterStartScanFailure(opId, error);
        return decision;
      case _NativeOpOutcome.succeeded:
        final availabilityError = _takePendingAvailabilityError();
        final streamError = _pendingScanError;
        _pendingScanError = null;
        if (availabilityError != null) {
          _pendingScanDevices.clear();
          await _cancelScanSubscription();
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(phase: BlePhase.idle, error: availabilityError),
            );
          }
          return decision;
        }
        if (streamError != null) {
          _pendingScanDevices.clear();
          await _reconcileAfterStartScanFailure(opId, streamError);
          return decision;
        }
        final buffered = List<BleScannedDevice>.unmodifiable(
          _pendingScanDevices,
        );
        _pendingScanDevices.clear();
        _setState(
          state.copyWith(
            phase: BlePhase.scanning,
            devices: buffered,
            hasScanned: true,
            clearError: true,
          ),
          scanTimerOpId: opId,
        );
        return decision;
    }
  }

  Future<BleActionDecision> stopScan() => _stopScan();

  Future<BleActionDecision> _stopScan({bool isAutoStop = false}) async {
    final decision = evaluateBleTransition(
      state: state,
      action: BleUserAction.stopScan,
    );
    if (!decision.isAllowed) {
      return decision;
    }

    final opId = ++_operationId;
    _pendingAvailabilityError = null;
    _setState(state.copyWith(phase: BlePhase.stoppingScan, clearError: true));

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    await _cancelScanSubscription();
    if (!_canContinue(opId)) return decision;

    final result = await _runNativeOp(
      kind: _NativeOpKind.stopScan,
      opId: opId,
      action: bleService.stopScan,
      timeout: timeouts.stopScan,
      isAutoStop: isAutoStop,
    );
    if (!_canContinue(opId)) return decision;

    switch (result.outcome) {
      case _NativeOpOutcome.timedOut:
        _setState(
          state.copyWith(
            phase: BlePhase.recoveryRequired,
            error: _takePendingAvailabilityError() ?? result.error,
          ),
        );
      case _NativeOpOutcome.failed:
        final availabilityError = _takePendingAvailabilityError();
        if (availabilityError != null) {
          _setState(
            state.copyWith(phase: BlePhase.idle, error: availabilityError),
          );
        } else {
          await _reconcileAfterStopScanFailure(
            opId,
            result.error!,
            startScanTimer: !isAutoStop,
          );
        }
      case _NativeOpOutcome.succeeded:
        _pendingAvailabilityError = null;
        _setState(state.copyWith(phase: BlePhase.idle, clearError: true));
    }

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
    _pendingConnectDisconnectError = null;
    _pendingAvailabilityError = null;
    _setState(
      state.copyWith(
        phase: BlePhase.connecting,
        deviceId: normalizedId,
        clearError: true,
      ),
    );

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    try {
      await bleService.ensurePermissions();
    } on Object catch (error) {
      final availabilityError = _takePendingAvailabilityError();
      if (availabilityError != null) {
        await _cancelScanSubscription();
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(
              phase: BlePhase.idle,
              clearDeviceId: true,
              error: availabilityError,
            ),
          );
        }
        return decision;
      }
      await _handlePreConnectFailure(opId, wasScanning, _toBleException(error));
      return decision;
    }
    if (!_canContinue(opId)) return decision;

    final postPermAvailabilityError = _takePendingAvailabilityError();
    if (postPermAvailabilityError != null) {
      await _cancelScanSubscription();
      if (_canContinue(opId)) {
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            clearDeviceId: true,
            error: postPermAvailabilityError,
          ),
        );
      }
      return decision;
    }

    BleAvailabilityState availability;
    try {
      availability = await bleService.getAvailabilityState(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (error) {
      final availabilityError = _takePendingAvailabilityError();
      if (availabilityError != null) {
        await _cancelScanSubscription();
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(
              phase: BlePhase.idle,
              clearDeviceId: true,
              error: availabilityError,
            ),
          );
        }
        return decision;
      }
      await _handlePreConnectFailure(opId, wasScanning, _toBleException(error));
      return decision;
    }
    if (!_canContinue(opId)) return decision;
    if (ref.read(bleAvailabilityProvider).hasError) {
      ref.invalidate(bleAvailabilityProvider);
    }

    final postCheckAvailabilityError = _takePendingAvailabilityError();
    if (postCheckAvailabilityError != null) {
      await _cancelScanSubscription();
      if (_canContinue(opId)) {
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            clearDeviceId: true,
            error: postCheckAvailabilityError,
          ),
        );
      }
      return decision;
    }

    if (availability != BleAvailabilityState.poweredOn) {
      await _handlePreConnectFailure(
        opId,
        wasScanning,
        _availabilityException(availability),
      );
      return decision;
    }

    if (wasScanning) {
      await _cancelScanSubscription();
      if (!_canContinue(opId)) return decision;

      final stopResult = await _runNativeOp(
        kind: _NativeOpKind.stopScan,
        opId: opId,
        action: bleService.stopScan,
        timeout: timeouts.stopScan,
      );
      if (!_canContinue(opId)) return decision;

      if (stopResult.outcome == _NativeOpOutcome.timedOut) {
        _setState(
          state.copyWith(
            phase: BlePhase.recoveryRequired,
            clearDeviceId: true,
            error: _takePendingAvailabilityError() ?? stopResult.error,
          ),
        );
        return decision;
      }
      final postStopAvailabilityError = _takePendingAvailabilityError();
      if (postStopAvailabilityError != null) {
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            clearDeviceId: true,
            error: postStopAvailabilityError,
          ),
        );
        return decision;
      }
      if (stopResult.outcome == _NativeOpOutcome.failed) {
        await _handlePreConnectFailure(opId, true, stopResult.error!);
        return decision;
      }
    }

    await _cancelConnectionSubscription();
    if (!_canContinue(opId)) return decision;

    final preConnectAvailabilityError = _takePendingAvailabilityError();
    if (preConnectAvailabilityError != null) {
      _setState(
        state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: true,
          error: preConnectAvailabilityError,
        ),
      );
      return decision;
    }

    _subscribeConnectionChanges(normalizedId, opId);

    final result = await _runNativeOp(
      kind: _NativeOpKind.connect,
      opId: opId,
      deviceId: normalizedId,
      action: () => bleService.connect(normalizedId),
      timeout: timeouts.connect,
      timeoutErrorCode: BleErrorCode.connectionTimeout,
    );
    if (!_canContinue(opId)) return decision;

    switch (result.outcome) {
      case _NativeOpOutcome.timedOut:
        final error =
            _takePendingAvailabilityError() ??
            _pendingConnectDisconnectError ??
            result.error!;
        _pendingConnectDisconnectError = null;
        await _cancelConnectionSubscription();
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: normalizedId,
              error: error,
            ),
          );
        }
        return decision;
      case _NativeOpOutcome.failed:
        final availabilityError = _takePendingAvailabilityError();
        final disconnectError = _pendingConnectDisconnectError;
        _pendingConnectDisconnectError = null;
        if (availabilityError != null) {
          await _cancelConnectionSubscription();
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(
                phase: BlePhase.idle,
                clearDeviceId: true,
                error: availabilityError,
              ),
            );
          }
          return decision;
        }
        if (disconnectError != null) {
          await _cleanupAfterLateConnectDisconnect(
            opId,
            normalizedId,
            disconnectError,
          );
          return decision;
        }
        await _reconcileAfterConnectFailure(opId, normalizedId, result.error!);
        return decision;
      case _NativeOpOutcome.succeeded:
        final availabilityError = _takePendingAvailabilityError();
        final disconnectError = _pendingConnectDisconnectError;
        _pendingConnectDisconnectError = null;
        if (availabilityError != null) {
          await _cancelConnectionSubscription();
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(
                phase: BlePhase.idle,
                clearDeviceId: true,
                error: availabilityError,
              ),
            );
          }
          return decision;
        }
        if (disconnectError != null) {
          await _cleanupAfterLateConnectDisconnect(
            opId,
            normalizedId,
            disconnectError,
          );
          return decision;
        }
        _setState(
          state.copyWith(
            phase: BlePhase.connected,
            deviceId: normalizedId,
            clearError: true,
          ),
        );
        return decision;
    }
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
    _pendingAvailabilityError = null;
    _setState(state.copyWith(phase: BlePhase.disconnecting, clearError: true));

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    await _cancelConnectionSubscription();
    if (!_canContinue(opId)) return decision;

    final result = await _runNativeOp(
      kind: _NativeOpKind.disconnect,
      opId: opId,
      deviceId: targetId,
      action: () => bleService.disconnect(targetId),
      timeout: timeouts.disconnect,
    );
    if (!_canContinue(opId)) return decision;

    if (result.outcome == _NativeOpOutcome.timedOut) {
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: targetId,
          error: _takePendingAvailabilityError() ?? result.error,
        ),
      );
      return decision;
    }

    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
      clearError: result.outcome == _NativeOpOutcome.succeeded,
    )) {
      return decision;
    }

    final disconnectError = result.error;

    BleNativeConnectionState nativeState;
    try {
      nativeState = await bleService.getConnectionState(
        targetId,
        timeout: timeouts.statusCheck,
      );
    } on Object catch (error) {
      if (!_canContinue(opId)) return decision;
      if (await _consumePendingAvailabilityToIdle(
        opId: opId,
        clearDeviceId: true,
        clearError: disconnectError == null,
      )) {
        return decision;
      }
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: targetId,
          error: disconnectError ?? _toBleException(error),
        ),
      );
      return decision;
    }
    if (!_canContinue(opId)) return decision;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
      clearError: disconnectError == null,
    )) {
      return decision;
    }

    switch (nativeState) {
      case BleNativeConnectionState.disconnected:
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            clearDeviceId: true,
            clearError: true,
          ),
        );
      case BleNativeConnectionState.connected:
        _subscribeConnectionChanges(targetId, opId);
        _setState(
          state.copyWith(
            phase: BlePhase.connected,
            deviceId: targetId,
            error:
                disconnectError ??
                const BleException(
                  code: BleErrorCode.unknown,
                  message:
                      'Device is still connected after disconnect attempt.',
                ),
          ),
        );
      case BleNativeConnectionState.connecting:
      case BleNativeConnectionState.disconnecting:
        _setState(
          state.copyWith(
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
    final timeouts = ref.read(bleTimeoutsProvider);

    try {
      final pending = _inFlightOp;
      if (pending != null && !pending.settled) {
        try {
          await pending.settledFuture.timeout(timeouts.statusCheck);
        } on TimeoutException {
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(
                phase: BlePhase.recoveryRequired,
                error: const BleException(
                  code: BleErrorCode.operationTimeout,
                  message: 'Previous BLE operation is still in progress.',
                ),
              ),
            );
          }
          return decision;
        }
        if (!_canContinue(opId)) return decision;
      }

      if (pending != null) {
        if (identical(_inFlightOp, pending)) {
          _inFlightOp = null;
        }
        await _reconcileSettledOp(
          opId: opId,
          tracked: pending,
          preserveError: null,
        );
        return decision;
      }

      await _cancelScanSubscription();
      await _cancelConnectionSubscription();
      if (!_canContinue(opId)) return decision;

      await _reconcileFromNativeSnapshot(
        opId: opId,
        targetDeviceId: state.deviceId,
        errorToKeep: null,
        allowConflictCleanup: true,
      );
      return decision;
    } finally {
      _isRecovering = false;
    }
  }

  // BLEの動作にタイムアウト監視とタイムアウト後の後処理を追加するラッパー
  Future<_NativeOpResult> _runNativeOp({
    required _NativeOpKind kind,
    required int opId,
    required Future<void> Function() action,
    required Duration timeout,
    BleErrorCode timeoutErrorCode = BleErrorCode.operationTimeout,
    String? deviceId,
    bool isAutoStop = false,
  }) {
    final tracked = _InFlightNativeOp(
      kind: kind,
      opId: opId,
      deviceId: deviceId,
      isAutoStop: isAutoStop,
    );
    final completion = Completer<_NativeOpResult>();
    _inFlightOp = tracked;

    tracked.onDisposeCancel = () {
      if (!completion.isCompleted) {
        completion.complete(
          const _NativeOpResult.failed(
            BleException(
              code: BleErrorCode.operationCancelled,
              message: 'BLE controller disposed.',
            ),
          ),
        );
      }
    };

    final timer = Timer(timeout, () {
      if (tracked.settled || completion.isCompleted) return;
      final timeoutError = BleException(
        code: timeoutErrorCode,
        message: 'BLE operation timed out.',
      );
      tracked.timedOutError = timeoutError;
      completion.complete(_NativeOpResult.timedOut(timeoutError));
    });
    tracked.timer = timer;

    final rawFuture = Future<void>.sync(action);
    tracked.settledFuture = rawFuture.then(
      (_) {
        timer.cancel();
        tracked
          ..settled = true
          ..succeeded = true;
        if (!completion.isCompleted) {
          if (identical(_inFlightOp, tracked)) {
            _inFlightOp = null;
          }
          completion.complete(const _NativeOpResult.succeeded());
        } else {
          unawaited(_onLateNativeOpSettled(tracked));
        }
      },
      onError: (Object error, StackTrace _) {
        timer.cancel();
        final bleError = _toBleException(error);
        tracked
          ..settled = true
          ..succeeded = false
          ..error = bleError;
        if (!completion.isCompleted) {
          if (identical(_inFlightOp, tracked)) {
            _inFlightOp = null;
          }
          completion.complete(_NativeOpResult.failed(bleError));
        } else {
          unawaited(_onLateNativeOpSettled(tracked));
        }
      },
    );

    return completion.future;
  }

  // タイムアウト後の後処理の窓口で、後処理が実行されていないかを確認してから後処理を実行する関数に渡す
  Future<void> _onLateNativeOpSettled(_InFlightNativeOp tracked) async {
    if (identical(_inFlightOp, tracked)) {
      _inFlightOp = null;
    }
    if (!ref.mounted || _isRecovering) return;
    if (state.phase != BlePhase.recoveryRequired) return;

    _isRecovering = true;
    final opId = ++_operationId;
    try {
      await _reconcileSettledOp(
        opId: opId,
        tracked: tracked,
        preserveError: tracked.timedOutError ?? state.error,
      );
    } finally {
      _isRecovering = false;
    }
  }

  // 実際に後処理をする関数
  Future<void> _reconcileSettledOp({
    required int opId,
    required _InFlightNativeOp tracked,
    required BleException? preserveError,
  }) async {
    await _cancelScanSubscription();
    await _cancelConnectionSubscription();
    if (!_canContinue(opId)) return;

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);
    final targetDeviceId = tracked.deviceId ?? state.deviceId;

    if (tracked.kind == _NativeOpKind.startScan) {
      bool nativeScanning;
      try {
        nativeScanning = await bleService.isScanning(
          timeout: timeouts.statusCheck,
        );
      } on Object catch (error) {
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: preserveError ?? _toBleException(error),
            ),
          );
        }
        return;
      }
      if (!_canContinue(opId)) return;

      if (nativeScanning) {
        final cleanupResult = await _runNativeOp(
          kind: _NativeOpKind.stopScan,
          opId: opId,
          action: bleService.stopScan,
          timeout: timeouts.stopScan,
        );
        if (!_canContinue(opId)) return;
        if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: preserveError ?? cleanupResult.error,
            ),
          );
          return;
        }

        try {
          nativeScanning = await bleService.isScanning(
            timeout: timeouts.statusCheck,
          );
        } on Object catch (error) {
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(
                phase: BlePhase.recoveryRequired,
                error: preserveError ?? _toBleException(error),
              ),
            );
          }
          return;
        }
        if (!_canContinue(opId)) return;

        if (nativeScanning) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: preserveError ?? cleanupResult.error,
            ),
          );
          return;
        }
      }
    } else if (tracked.kind == _NativeOpKind.connect &&
        tracked.deviceId != null) {
      BleNativeConnectionState nativeConnection;
      try {
        nativeConnection = await bleService.getConnectionState(
          tracked.deviceId!,
          timeout: timeouts.statusCheck,
        );
      } on Object catch (error) {
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: tracked.deviceId,
              error: preserveError ?? _toBleException(error),
            ),
          );
        }
        return;
      }
      if (!_canContinue(opId)) return;

      if (nativeConnection != BleNativeConnectionState.disconnected) {
        final cleanupResult = await _runNativeOp(
          kind: _NativeOpKind.disconnect,
          opId: opId,
          deviceId: tracked.deviceId,
          action: () => bleService.disconnect(tracked.deviceId!),
          timeout: timeouts.disconnect,
        );
        if (!_canContinue(opId)) return;
        if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: tracked.deviceId,
              error: preserveError ?? cleanupResult.error,
            ),
          );
          return;
        }

        try {
          nativeConnection = await bleService.getConnectionState(
            tracked.deviceId!,
            timeout: timeouts.statusCheck,
          );
        } on Object catch (error) {
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(
                phase: BlePhase.recoveryRequired,
                deviceId: tracked.deviceId,
                error: preserveError ?? _toBleException(error),
              ),
            );
          }
          return;
        }
        if (!_canContinue(opId)) return;

        if (nativeConnection != BleNativeConnectionState.disconnected) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: tracked.deviceId,
              error: preserveError ?? cleanupResult.error,
            ),
          );
          return;
        }
      }
    }

    await _reconcileFromNativeSnapshot(
      opId: opId,
      targetDeviceId: targetDeviceId,
      errorToKeep: preserveError,
      allowConflictCleanup: false,
      startScanTimer: !tracked.isAutoStop,
    );
  }

  Future<void> _reconcileFromNativeSnapshot({
    required int opId,
    required String? targetDeviceId,
    required BleException? errorToKeep,
    required bool allowConflictCleanup,
    bool startScanTimer = true,
  }) async {
    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (error) {
      if (_canContinue(opId)) {
        _setState(
          state.copyWith(
            phase: BlePhase.recoveryRequired,
            error: errorToKeep ?? _toBleException(error),
          ),
        );
      }
      return;
    }
    if (!_canContinue(opId)) return;

    var nativeConnection = BleNativeConnectionState.disconnected;
    if (targetDeviceId != null) {
      try {
        nativeConnection = await bleService.getConnectionState(
          targetDeviceId,
          timeout: timeouts.statusCheck,
        );
      } on Object catch (error) {
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: errorToKeep ?? _toBleException(error),
            ),
          );
        }
        return;
      }
      if (!_canContinue(opId)) return;

      if (nativeConnection == BleNativeConnectionState.connecting ||
          nativeConnection == BleNativeConnectionState.disconnecting) {
        if (!allowConflictCleanup) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error:
                  errorToKeep ??
                  const BleException(
                    code: BleErrorCode.unknown,
                    message:
                        'Device remained in a transitional connection state.',
                  ),
            ),
          );
          return;
        }

        final cleanupResult = await _runNativeOp(
          kind: _NativeOpKind.disconnect,
          opId: opId,
          deviceId: targetDeviceId,
          action: () => bleService.disconnect(targetDeviceId),
          timeout: timeouts.disconnect,
        );
        if (!_canContinue(opId)) return;
        if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: errorToKeep ?? cleanupResult.error,
            ),
          );
          return;
        }

        try {
          nativeConnection = await bleService.getConnectionState(
            targetDeviceId,
            timeout: timeouts.statusCheck,
          );
        } on Object catch (error) {
          if (_canContinue(opId)) {
            _setState(
              state.copyWith(
                phase: BlePhase.recoveryRequired,
                error: errorToKeep ?? _toBleException(error),
              ),
            );
          }
          return;
        }
        if (!_canContinue(opId)) return;

        if (nativeConnection == BleNativeConnectionState.connecting ||
            nativeConnection == BleNativeConnectionState.disconnecting) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error:
                  errorToKeep ??
                  const BleException(
                    code: BleErrorCode.unknown,
                    message:
                        'Device remained in a transitional connection state.',
                  ),
            ),
          );
          return;
        }
      }
    }

    if (nativeConnection == BleNativeConnectionState.connected &&
        nativeScanning) {
      if (!allowConflictCleanup) {
        _setState(
          state.copyWith(
            phase: BlePhase.recoveryRequired,
            error:
                errorToKeep ??
                const BleException(
                  code: BleErrorCode.scanFailed,
                  message: 'Failed to stop scan while device is connected.',
                ),
          ),
        );
        return;
      }

      final cleanupResult = await _runNativeOp(
        kind: _NativeOpKind.stopScan,
        opId: opId,
        action: bleService.stopScan,
        timeout: timeouts.stopScan,
      );
      if (!_canContinue(opId)) return;
      if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
        _setState(
          state.copyWith(
            phase: BlePhase.recoveryRequired,
            error: errorToKeep ?? cleanupResult.error,
          ),
        );
        return;
      }

      try {
        nativeScanning = await bleService.isScanning(
          timeout: timeouts.statusCheck,
        );
      } on Object catch (error) {
        if (_canContinue(opId)) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              error: errorToKeep ?? _toBleException(error),
            ),
          );
        }
        return;
      }
      if (!_canContinue(opId)) return;

      if (nativeScanning) {
        _setState(
          state.copyWith(
            phase: BlePhase.recoveryRequired,
            error:
                errorToKeep ??
                const BleException(
                  code: BleErrorCode.scanFailed,
                  message: 'Failed to stop scan while device is connected.',
                ),
          ),
        );
        return;
      }
    }

    if (nativeConnection == BleNativeConnectionState.connected &&
        targetDeviceId != null) {
      _subscribeConnectionChanges(targetDeviceId, opId);
      _setState(
        state.copyWith(
          phase: BlePhase.connected,
          deviceId: targetDeviceId,
          error: errorToKeep,
          clearError: errorToKeep == null,
        ),
      );
    } else if (nativeScanning) {
      _subscribeScanStream(opId);
      _setState(
        state.copyWith(
          phase: BlePhase.scanning,
          clearDeviceId: true,
          error: errorToKeep,
          clearError: errorToKeep == null,
        ),
        scanTimerOpId: startScanTimer ? opId : null,
      );
    } else {
      _setState(
        state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: true,
          error: errorToKeep,
          clearError: errorToKeep == null,
        ),
      );
    }
  }

  Future<void> _reconcileAfterStartScanFailure(
    int opId,
    BleException startError,
  ) async {
    await _cancelScanSubscription();
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(opId: opId)) return;

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(opId: opId)) return;
      _setState(
        state.copyWith(phase: BlePhase.recoveryRequired, error: startError),
      );
      return;
    }
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(opId: opId)) return;

    if (!nativeScanning) {
      _setState(state.copyWith(phase: BlePhase.idle, error: startError));
      return;
    }

    final cleanupResult = await _runNativeOp(
      kind: _NativeOpKind.stopScan,
      opId: opId,
      action: bleService.stopScan,
      timeout: timeouts.stopScan,
    );
    if (!_canContinue(opId)) return;
    if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          error: _takePendingAvailabilityError() ?? startError,
        ),
      );
      return;
    }
    if (await _consumePendingAvailabilityToIdle(opId: opId)) return;

    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(opId: opId)) return;
      _setState(
        state.copyWith(phase: BlePhase.recoveryRequired, error: startError),
      );
      return;
    }
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(opId: opId)) return;

    _setState(
      state.copyWith(
        phase: nativeScanning ? BlePhase.recoveryRequired : BlePhase.idle,
        error: startError,
      ),
    );
  }

  Future<void> _reconcileAfterStopScanFailure(
    int opId,
    BleException stopError, {
    required bool startScanTimer,
  }) async {
    if (!_canContinue(opId)) return;

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(
        opId: opId,
        cancelScanSubscription: true,
      )) {
        return;
      }
      _setState(
        state.copyWith(phase: BlePhase.recoveryRequired, error: stopError),
      );
      return;
    }
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      cancelScanSubscription: true,
    )) {
      return;
    }

    if (nativeScanning) {
      _subscribeScanStream(opId);
      _setState(
        state.copyWith(phase: BlePhase.scanning, error: stopError),
        scanTimerOpId: startScanTimer ? opId : null,
      );
    } else {
      _setState(state.copyWith(phase: BlePhase.idle, error: stopError));
    }
  }

  Future<void> _handlePreConnectFailure(
    int opId,
    bool wasScanning,
    BleException error,
  ) async {
    if (!_canContinue(opId)) return;

    if (!wasScanning) {
      _setState(
        state.copyWith(phase: BlePhase.idle, clearDeviceId: true, error: error),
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
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(
        opId: opId,
        clearDeviceId: true,
      )) {
        return;
      }
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          clearDeviceId: true,
          error: error,
        ),
      );
      return;
    }
    if (!_canContinue(opId)) return;

    await _cancelScanSubscription();
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
    )) {
      return;
    }

    if (nativeScanning) {
      _subscribeScanStream(opId);
      _setState(
        state.copyWith(
          phase: BlePhase.scanning,
          clearDeviceId: true,
          error: error,
        ),
        scanTimerOpId: opId,
      );
    } else {
      _setState(
        state.copyWith(phase: BlePhase.idle, clearDeviceId: true, error: error),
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
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(
        opId: opId,
        clearDeviceId: true,
      )) {
        return;
      }
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: deviceId,
          error: connectError,
        ),
      );
      return;
    }
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
      cancelConnectionSubscription: true,
    )) {
      return;
    }

    final disconnectError = _pendingConnectDisconnectError;
    _pendingConnectDisconnectError = null;
    if (disconnectError != null) {
      await _cleanupAfterLateConnectDisconnect(opId, deviceId, disconnectError);
      return;
    }

    switch (nativeState) {
      case BleNativeConnectionState.connected:
        if (_connectionSubscription == null) {
          _subscribeConnectionChanges(deviceId, opId);
        }
        _setState(
          state.copyWith(
            phase: BlePhase.connected,
            deviceId: deviceId,
            clearError: true,
          ),
        );
      case BleNativeConnectionState.disconnected:
        await _cancelConnectionSubscription();
        if (!_canContinue(opId)) return;
        if (await _consumePendingAvailabilityToIdle(
          opId: opId,
          clearDeviceId: true,
        )) {
          return;
        }
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            clearDeviceId: true,
            error: connectError,
          ),
        );
      case BleNativeConnectionState.connecting:
      case BleNativeConnectionState.disconnecting:
        await _cancelConnectionSubscription();
        if (!_canContinue(opId)) return;
        if (await _consumePendingAvailabilityToIdle(
          opId: opId,
          clearDeviceId: true,
        )) {
          return;
        }

        final cleanupResult = await _runNativeOp(
          kind: _NativeOpKind.disconnect,
          opId: opId,
          deviceId: deviceId,
          action: () => bleService.disconnect(deviceId),
          timeout: timeouts.disconnect,
        );
        if (!_canContinue(opId)) return;
        if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: deviceId,
              error: _takePendingAvailabilityError() ?? connectError,
            ),
          );
          return;
        }
        if (await _consumePendingAvailabilityToIdle(
          opId: opId,
          clearDeviceId: true,
        )) {
          return;
        }

        try {
          nativeState = await bleService.getConnectionState(
            deviceId,
            timeout: timeouts.statusCheck,
          );
        } on Object catch (_) {
          if (!_canContinue(opId)) return;
          if (await _consumePendingAvailabilityToIdle(
            opId: opId,
            clearDeviceId: true,
          )) {
            return;
          }
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: deviceId,
              error: connectError,
            ),
          );
          return;
        }
        if (!_canContinue(opId)) return;
        if (await _consumePendingAvailabilityToIdle(
          opId: opId,
          clearDeviceId: true,
        )) {
          return;
        }

        if (nativeState == BleNativeConnectionState.disconnected) {
          _setState(
            state.copyWith(
              phase: BlePhase.idle,
              clearDeviceId: true,
              error: connectError,
            ),
          );
        } else {
          _setState(
            state.copyWith(
              phase: BlePhase.recoveryRequired,
              deviceId: deviceId,
              error: connectError,
            ),
          );
        }
    }
  }

  Future<void> _cleanupAfterLateConnectDisconnect(
    int opId,
    String deviceId,
    BleException disconnectError,
  ) async {
    await _cancelConnectionSubscription();
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
    )) {
      return;
    }

    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    BleNativeConnectionState nativeState;
    try {
      nativeState = await bleService.getConnectionState(
        deviceId,
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(
        opId: opId,
        clearDeviceId: true,
      )) {
        return;
      }
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: deviceId,
          error: disconnectError,
        ),
      );
      return;
    }
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
    )) {
      return;
    }

    if (nativeState == BleNativeConnectionState.disconnected) {
      _setState(
        state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: true,
          error: disconnectError,
        ),
      );
      return;
    }

    final cleanupResult = await _runNativeOp(
      kind: _NativeOpKind.disconnect,
      opId: opId,
      deviceId: deviceId,
      action: () => bleService.disconnect(deviceId),
      timeout: timeouts.disconnect,
    );
    if (!_canContinue(opId)) return;
    if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: deviceId,
          error: _takePendingAvailabilityError() ?? disconnectError,
        ),
      );
      return;
    }
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
    )) {
      return;
    }

    try {
      nativeState = await bleService.getConnectionState(
        deviceId,
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(
        opId: opId,
        clearDeviceId: true,
      )) {
        return;
      }
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: deviceId,
          error: disconnectError,
        ),
      );
      return;
    }
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      clearDeviceId: true,
    )) {
      return;
    }

    if (nativeState == BleNativeConnectionState.disconnected) {
      _setState(
        state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: true,
          error: disconnectError,
        ),
      );
    } else {
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          deviceId: deviceId,
          error: disconnectError,
        ),
      );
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
    if (!_canContinue(opId)) return;

    if (state.phase == BlePhase.startingScan) {
      if (_pendingScanError != null) return;
      _upsertDevice(_pendingScanDevices, device);
      return;
    }
    if (state.phase != BlePhase.scanning) return;

    final updated = List<BleScannedDevice>.of(state.devices);
    _upsertDevice(updated, device);

    _setState(
      state.copyWith(devices: List<BleScannedDevice>.unmodifiable(updated)),
    );
  }

  void _upsertDevice(List<BleScannedDevice> list, BleScannedDevice device) {
    final normalizedDeviceId = _normalizeDeviceId(device.deviceId);
    final index = list.indexWhere(
      (d) => _normalizeDeviceId(d.deviceId) == normalizedDeviceId,
    );
    if (index >= 0) {
      list[index] = device;
    } else {
      list.add(device);
    }
  }

  void _onScanError(Object error, int opId) {
    if (!_canContinue(opId)) return;

    if (state.phase == BlePhase.startingScan) {
      _pendingScanError ??= _toBleException(error);
      _pendingScanDevices.clear();
      unawaited(_cancelScanSubscription());
      return;
    }
    if (state.phase != BlePhase.scanning) return;

    final errorOpId = ++_operationId;
    _pendingAvailabilityError = null;
    final bleError = _toBleException(error);
    unawaited(_cancelScanSubscription());
    _setState(state.copyWith(phase: BlePhase.stoppingScan, error: bleError));
    unawaited(_stopScanAfterStreamError(errorOpId, bleError));
  }

  Future<void> _stopScanAfterStreamError(
    int opId,
    BleException bleError,
  ) async {
    final bleService = ref.read(bleServiceProvider);
    final timeouts = ref.read(bleTimeoutsProvider);

    final cleanupResult = await _runNativeOp(
      kind: _NativeOpKind.stopScan,
      opId: opId,
      action: bleService.stopScan,
      timeout: timeouts.stopScan,
    );
    if (!_canContinue(opId)) return;
    if (cleanupResult.outcome == _NativeOpOutcome.timedOut) {
      _setState(
        state.copyWith(
          phase: BlePhase.recoveryRequired,
          error: _takePendingAvailabilityError() ?? bleError,
        ),
      );
      return;
    }

    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      cancelScanSubscription: true,
    )) {
      return;
    }

    bool nativeScanning;
    try {
      nativeScanning = await bleService.isScanning(
        timeout: timeouts.statusCheck,
      );
    } on Object catch (_) {
      if (!_canContinue(opId)) return;
      if (await _consumePendingAvailabilityToIdle(
        opId: opId,
        cancelScanSubscription: true,
      )) {
        return;
      }
      _setState(
        state.copyWith(phase: BlePhase.recoveryRequired, error: bleError),
      );
      return;
    }
    if (!_canContinue(opId)) return;
    if (await _consumePendingAvailabilityToIdle(
      opId: opId,
      cancelScanSubscription: true,
    )) {
      return;
    }

    _setState(
      state.copyWith(
        phase: nativeScanning ? BlePhase.recoveryRequired : BlePhase.idle,
        error: bleError,
      ),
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

    final disconnectError = BleException(
      code: event.errorCode ?? BleErrorCode.deviceDisconnected,
      message: event.errorMessage ?? '',
    );

    if (state.phase == BlePhase.connecting) {
      _pendingConnectDisconnectError ??= disconnectError;
      unawaited(_cancelConnectionSubscription());
      return;
    }

    _operationId++;
    unawaited(_cancelConnectionSubscription());
    _setState(
      state.copyWith(
        phase: BlePhase.idle,
        clearDeviceId: true,
        error: disconnectError,
      ),
    );
  }

  void _onConnectionError(Object error, int opId) {
    if (!_canContinue(opId)) return;
    if (state.phase != BlePhase.connected &&
        state.phase != BlePhase.connecting) {
      return;
    }

    _setState(state.copyWith(error: _toBleException(error)));
  }

  void _onAvailabilityChanged(AsyncValue<BleAvailabilityState> next) {
    if (!ref.mounted) return;
    if (next is! AsyncData<BleAvailabilityState>) return;

    final availability = next.value;
    if (!_isUnavailableTrigger(availability)) return;

    final error = _availabilityException(availability);
    switch (state.phase) {
      case BlePhase.idle:
      case BlePhase.recoveryRequired:
        return;
      case BlePhase.scanning:
        _operationId++;
        unawaited(_cancelScanSubscription());
        _setState(state.copyWith(phase: BlePhase.idle, error: error));
      case BlePhase.connected:
        _operationId++;
        unawaited(_cancelConnectionSubscription());
        _setState(
          state.copyWith(
            phase: BlePhase.idle,
            clearDeviceId: true,
            error: error,
          ),
        );
      case BlePhase.startingScan:
        _pendingAvailabilityError ??= error;
        _pendingScanDevices.clear();
        unawaited(_cancelScanSubscription());
      case BlePhase.connecting:
        _pendingAvailabilityError ??= error;
        unawaited(_cancelScanSubscription());
        unawaited(_cancelConnectionSubscription());
      case BlePhase.stoppingScan:
      case BlePhase.disconnecting:
        _pendingAvailabilityError ??= error;
    }
  }

  bool _isUnavailableTrigger(BleAvailabilityState availability) {
    return switch (availability) {
      BleAvailabilityState.poweredOff ||
      BleAvailabilityState.unauthorized ||
      BleAvailabilityState.unsupported ||
      BleAvailabilityState.resetting => true,
      BleAvailabilityState.poweredOn || BleAvailabilityState.unknown => false,
    };
  }

  BleException _availabilityException(BleAvailabilityState availability) {
    if (availability == BleAvailabilityState.unauthorized) {
      return const BleException(
        code: BleErrorCode.permissionDenied,
        message: 'Bluetooth permission is not granted (unauthorized).',
      );
    }
    return BleException(
      code: BleErrorCode.bluetoothUnavailable,
      message: 'Bluetooth is not powered on (${availability.name}).',
    );
  }

  BleException? _takePendingAvailabilityError() {
    final error = _pendingAvailabilityError;
    _pendingAvailabilityError = null;
    return error;
  }

  Future<bool> _consumePendingAvailabilityToIdle({
    required int opId,
    bool clearDeviceId = false,
    bool clearError = false,
    bool cancelScanSubscription = false,
    bool cancelConnectionSubscription = false,
  }) async {
    final availabilityError = _takePendingAvailabilityError();
    if (availabilityError == null) {
      return false;
    }
    if (cancelScanSubscription) {
      await _cancelScanSubscription();
    }
    if (cancelConnectionSubscription) {
      await _cancelConnectionSubscription();
    }
    if (_canContinue(opId)) {
      _setState(
        state.copyWith(
          phase: BlePhase.idle,
          clearDeviceId: clearDeviceId,
          error: clearError ? null : availabilityError,
          clearError: clearError,
        ),
      );
    }
    return true;
  }

  void _setState(BleControllerState next, {int? scanTimerOpId}) {
    if (next.phase != BlePhase.scanning) {
      _cancelScanDurationTimer();
    }
    state = next;
    if (scanTimerOpId != null &&
        _canContinue(scanTimerOpId) &&
        state.phase == BlePhase.scanning) {
      _startScanDurationTimer(scanTimerOpId);
    }
  }

  void _startScanDurationTimer(int opId) {
    _cancelScanDurationTimer();
    final duration = ref.read(bleTimeoutsProvider).scanDuration;
    _scanDurationTimer = Timer(duration, () {
      _scanDurationTimer = null;
      if (!_canContinue(opId) || state.phase != BlePhase.scanning) return;
      unawaited(_stopScan(isAutoStop: true));
    });
  }

  void _cancelScanDurationTimer() {
    _scanDurationTimer?.cancel();
    _scanDurationTimer = null;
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
