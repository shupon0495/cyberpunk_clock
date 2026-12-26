import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_connection_state.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:universal_ble/universal_ble.dart'
    show BleConnectionChange, UniversalBleException;

part 'ble_connection_provider.g.dart';

@Riverpod(keepAlive: true)
class BleConnection extends _$BleConnection {
  StreamSubscription<BleConnectionChange>? _connectionSubscription;

  @override
  BleConnectionState build() {
    ref.onDispose(() {
      unawaited(_connectionSubscription?.cancel());
      _connectionSubscription = null;
    });
    return const BleConnectionState();
  }

  Future<void> connect(String deviceId) async {
    if (state.deviceId == deviceId &&
        (state.status == BleConnectionStatus.connected ||
            state.status == BleConnectionStatus.connecting)) {
      return;
    }

    if (state.deviceId != null && state.deviceId != deviceId) {
      await disconnect();
    }

    final bleService = ref.read(bleServiceProvider);

    await _connectionSubscription?.cancel();
    _connectionSubscription = null;

    state = BleConnectionState(
      status: BleConnectionStatus.connecting,
      deviceId: deviceId,
    );

    _connectionSubscription = bleService
        .connectionChangeStream(deviceId)
        .listen(_onConnectionChange);

    try {
      await bleService.connect(deviceId);
      if (!ref.mounted) return;
      state = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: deviceId,
      );
    } on Object catch (error) {
      await _connectionSubscription?.cancel();
      _connectionSubscription = null;
      if (!ref.mounted) return;
      state = BleConnectionState(errorMessage: _formatError(error));
    }
  }

  Future<void> disconnect() async {
    final targetId = state.deviceId;
    if (targetId == null) return;

    final bleService = ref.read(bleServiceProvider);

    await _connectionSubscription?.cancel();
    _connectionSubscription = null;

    state = state.copyWith(
      status: BleConnectionStatus.disconnecting,
      clearError: true,
    );

    try {
      await bleService.disconnect(targetId);
      if (!ref.mounted) return;
      state = const BleConnectionState();
    } on Object catch (error) {
      if (!ref.mounted) return;
      state = BleConnectionState(errorMessage: _formatError(error));
    }
  }

  void _onConnectionChange(BleConnectionChange change) {
    if (!ref.mounted) return;
    if (state.deviceId != change.deviceId) return;

    if (change.isConnected) {
      state = BleConnectionState(
        status: BleConnectionStatus.connected,
        deviceId: change.deviceId,
      );
      return;
    }

    unawaited(_connectionSubscription?.cancel());
    _connectionSubscription = null;

    state = BleConnectionState(
      errorMessage: change.error ?? change.errorCode?.name,
    );
  }

  String _formatError(Object error) {
    if (error is UniversalBleException) {
      return error.message.isNotEmpty ? error.message : error.code.name;
    }
    return error.toString();
  }
}
