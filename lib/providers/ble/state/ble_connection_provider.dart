import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_connection_provider.g.dart';

@Riverpod(keepAlive: true)
class BleConnection extends _$BleConnection {
  StreamSubscription<BleConnectionEvent>? _connectionSubscription;
  Future<bool>? _pendingDisconnect;
  int _operationId = 0;

  @override
  BleConnectionState build() {
    ref.onDispose(() {
      _operationId++;
      unawaited(_connectionSubscription?.cancel());
      _connectionSubscription = null;
    });
    return const BleConnectionState();
  }

  Future<void> connect(String deviceId) async {
    final normalizedId = _normalizeDeviceId(deviceId);
    final currentId = state.deviceId;
    if (currentId != null &&
        _normalizeDeviceId(currentId) == normalizedId &&
        (state.status == BleConnectionStatus.connected ||
            state.status == BleConnectionStatus.connecting)) {
      return;
    }

    final opId = ++_operationId;

    var previousDisconnected = false;
    final pendingDisconnect = _pendingDisconnect;
    if (pendingDisconnect != null) {
      previousDisconnected = await pendingDisconnect;
      if (!ref.mounted || _operationId != opId) return;
    }

    final activeId = state.deviceId;
    if (!previousDisconnected &&
        activeId != null &&
        _normalizeDeviceId(activeId) != normalizedId) {
      final disconnected = await _disconnectCurrent(opId);
      if (!disconnected || !ref.mounted || _operationId != opId) return;
    }

    final bleService = ref.read(bleServiceProvider);

    await _connectionSubscription?.cancel();
    if (!ref.mounted || _operationId != opId) return;
    _connectionSubscription = null;

    state = BleConnectionState(
      status: BleConnectionStatus.connecting,
      deviceId: normalizedId,
    );

    _subscribeConnectionChanges(normalizedId, opId);

    try {
      await bleService.connect(normalizedId);
      if (!ref.mounted || _operationId != opId) {
        final shouldDisconnect =
            !ref.mounted ||
            state.deviceId == null ||
            _normalizeDeviceId(state.deviceId!) != normalizedId;
        if (shouldDisconnect) {
          try {
            await bleService.disconnect(normalizedId);
          } on Object catch (_) {}
        }
        return;
      }
      state = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: normalizedId,
      );
    } on Object catch (error) {
      if (!ref.mounted || _operationId != opId) return;
      await _connectionSubscription?.cancel();
      if (!ref.mounted || _operationId != opId) return;
      _connectionSubscription = null;
      state = BleConnectionState(errorMessage: _formatError(error));
    }
  }

  Future<void> disconnect() async {
    final pendingDisconnect = _pendingDisconnect;
    if (pendingDisconnect != null) {
      final opId = ++_operationId;
      final disconnected = await pendingDisconnect;
      if (!ref.mounted || _operationId != opId) return;
      if (disconnected) {
        state = const BleConnectionState();
      } else {
        await _disconnectCurrent(opId);
      }
      return;
    }
    if (state.deviceId == null) return;

    final opId = ++_operationId;
    await _disconnectCurrent(opId);
  }

  Future<bool> _disconnectCurrent(int opId) async {
    final targetId = state.deviceId;
    if (targetId == null) return true;

    final previousStatus = state.status;
    final bleService = ref.read(bleServiceProvider);
    final disconnectCompleter = Completer<bool>();
    _pendingDisconnect = disconnectCompleter.future;

    var succeeded = false;
    try {
      await _connectionSubscription?.cancel();
      if (!ref.mounted || _operationId != opId) return false;
      _connectionSubscription = null;

      state = state.copyWith(
        status: BleConnectionStatus.disconnecting,
        clearError: true,
      );

      try {
        await bleService.disconnect(targetId);
        succeeded = true;
        if (!ref.mounted || _operationId != opId) return true;
        state = const BleConnectionState();
        return true;
      } on Object catch (error) {
        if (!ref.mounted || _operationId != opId) return false;
        final restoredStatus = previousStatus == BleConnectionStatus.connected
            ? BleConnectionStatus.connected
            : BleConnectionStatus.disconnected;
        _subscribeConnectionChanges(targetId, opId);
        state = BleConnectionState(
          status: restoredStatus,
          deviceId: targetId,
          errorMessage: _formatError(error),
        );
        return false;
      }
    } finally {
      if (!disconnectCompleter.isCompleted) {
        disconnectCompleter.complete(succeeded);
      }
      if (identical(_pendingDisconnect, disconnectCompleter.future)) {
        _pendingDisconnect = null;
      }
    }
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
    if (!ref.mounted || _operationId != opId) return;
    final currentId = state.deviceId;
    if (currentId == null ||
        _normalizeDeviceId(currentId) != _normalizeDeviceId(event.deviceId)) {
      return;
    }

    if (event.isConnected) {
      state = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: _normalizeDeviceId(event.deviceId),
      );
      return;
    }

    _operationId++;
    unawaited(_connectionSubscription?.cancel());
    _connectionSubscription = null;

    state = BleConnectionState(
      errorMessage: event.errorMessage ?? event.errorCode,
    );
  }

  void _onConnectionError(Object error, int opId) {
    if (!ref.mounted || _operationId != opId) return;

    unawaited(_connectionSubscription?.cancel());
    _connectionSubscription = null;

    state = state.copyWith(errorMessage: _formatError(error));
  }

  String _normalizeDeviceId(String deviceId) => deviceId.toLowerCase();

  String _formatError(Object error) {
    if (error is BleException) {
      return error.displayMessage;
    }
    return error.toString();
  }
}
