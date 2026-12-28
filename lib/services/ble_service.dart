import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_native_connection_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:flutter/services.dart';
import 'package:universal_ble/universal_ble.dart';

class BleService {
  const new();

  Stream<BleAvailabilityState> get availabilityStream =>
      _guardStream(UniversalBle.availabilityStream.map(_toAvailabilityState));

  // BLEライブラリから送られるスキャン結果とエラーを含むstreamを受け取る
  // エラーの処理に関しては_guardStreamで定義している
  Stream<BleScannedDevice> get scanStream => _guardStream(
    UniversalBle.scanStream.map(
      (device) => BleScannedDevice(
        deviceId: device.deviceId,
        name: device.name,
        rssi: device.rssi,
        services: List<String>.unmodifiable(device.services),
      ),
    ),
  );

  Stream<BleConnectionEvent> connectionChangeStream(String deviceId) {
    return _guardStream(
      UniversalBle.connectionChangeStream(deviceId).map((change) {
        final mappedErrorCode = change.errorCode == null
            ? null
            : _mapErrorCode(change.errorCode!);
        return BleConnectionEvent(
          deviceId: change.deviceId,
          isConnected: change.isConnected,
          errorMessage: change.error ?? mappedErrorCode?.name,
          errorCode: mappedErrorCode,
        );
      }),
    );
  }

  Future<void> ensurePermissions() => _guard(() async {
    final granted = await UniversalBle.hasPermissions();
    if (!granted) {
      await UniversalBle.requestPermissions();
    }
  });

  Future<BleAvailabilityState> getAvailabilityState({Duration? timeout}) =>
      _guard(() async {
        final state = await UniversalBle.getBluetoothAvailabilityState();
        return _toAvailabilityState(state);
      }, timeout: timeout);

  Future<bool> isScanning({Duration? timeout}) =>
      _guard(UniversalBle.isScanning, timeout: timeout);

  Future<BleNativeConnectionState> getConnectionState(
    String deviceId, {
    Duration? timeout,
  }) => _guard(() async {
    final state = await UniversalBle.getConnectionState(
      deviceId,
      timeout: timeout,
    );
    return _toNativeConnectionState(state);
  }, timeout: timeout);

  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
    Duration? timeout,
  }) => _guard(() async {
    final scanFilter = (serviceUuids != null && serviceUuids.isNotEmpty)
        ? ScanFilter(withServices: serviceUuids)
        : null;

    await UniversalBle.startScan(
      scanFilter: scanFilter,
      skipDuplicates: skipDuplicates,
    );
  }, timeout: timeout);

  Future<void> stopScan({Duration? timeout}) =>
      _guard(UniversalBle.stopScan, timeout: timeout);

  Future<void> connect(String deviceId, {Duration? timeout}) => _guard(
    () => UniversalBle.connect(deviceId, timeout: timeout),
    timeout: timeout,
    timeoutErrorCode: BleErrorCode.connectionTimeout,
  );

  Future<void> disconnect(String deviceId, {Duration? timeout}) =>
      _guard(() => UniversalBle.disconnect(deviceId), timeout: timeout);

  // Future型に対してtimeout設定を包んで渡し、かつBLEライブラリからのerrorを独自変数にして返すためのヘルパー関数
  Future<T> _guard<T>(
    Future<T> Function() action, {
    Duration? timeout,
    BleErrorCode timeoutErrorCode = BleErrorCode.operationTimeout,
  }) async {
    try {
      final future = action();
      return timeout == null ? await future : await future.timeout(timeout);
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _toBleException(error, timeoutErrorCode: timeoutErrorCode),
        stackTrace,
      );
    }
  }

  /// Stream型に対してtimeout設定を包んで渡し、かつBLEライブラリからのerrorを独自変数にして返すためのヘルパー関数
  Stream<T> _guardStream<T>(Stream<T> stream) {
    return stream.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleData: (data, sink) => sink.add(data),
        handleError: (error, stackTrace, sink) {
          sink.addError(_toBleException(error), stackTrace);
        },
      ),
    );
  }

  BleException _toBleException(
    Object error, {
    BleErrorCode timeoutErrorCode = BleErrorCode.operationTimeout,
  }) {
    if (error is BleException) {
      return error;
    }
    if (error is TimeoutException) {
      return BleException(
        code: timeoutErrorCode,
        message: error.message ?? 'BLE operation timed out.',
      );
    }
    if (error is UniversalBleException) {
      return BleException(
        code: _mapErrorCode(error.code),
        message: error.message,
      );
    }
    if (error is PlatformException) {
      final parsed = UniversalBleException.fromError(error);
      return BleException(
        code: _mapErrorCode(parsed.code),
        message: parsed.message,
      );
    }
    return BleException(code: BleErrorCode.unknown, message: error.toString());
  }

  BleErrorCode _mapErrorCode(UniversalBleErrorCode code) {
    return switch (code) {
      UniversalBleErrorCode.bluetoothUnauthorized ||
      UniversalBleErrorCode.bluetoothNotAllowed ||
      UniversalBleErrorCode.accessDenied ||
      UniversalBleErrorCode.insufficientAuthorization =>
        BleErrorCode.permissionDenied,
      UniversalBleErrorCode.bluetoothNotAvailable ||
      UniversalBleErrorCode.bluetoothNotEnabled ||
      UniversalBleErrorCode.webBluetoothGloballyDisabled ||
      UniversalBleErrorCode.notSupported => BleErrorCode.bluetoothUnavailable,
      UniversalBleErrorCode.connectionTimeout => BleErrorCode.connectionTimeout,
      UniversalBleErrorCode.operationTimeout ||
      UniversalBleErrorCode.pairingTimeout => BleErrorCode.operationTimeout,
      UniversalBleErrorCode.connectionFailed ||
      UniversalBleErrorCode.connectionRejected ||
      UniversalBleErrorCode.connectionLimitExceeded ||
      UniversalBleErrorCode.connectionAlreadyExists ||
      UniversalBleErrorCode.connectionInProgress ||
      UniversalBleErrorCode.deviceNotFound => BleErrorCode.connectionFailed,
      UniversalBleErrorCode.deviceDisconnected ||
      UniversalBleErrorCode.connectionTerminated =>
        BleErrorCode.deviceDisconnected,
      UniversalBleErrorCode.scanFailed ||
      UniversalBleErrorCode.stoppingScanInProgress => BleErrorCode.scanFailed,
      UniversalBleErrorCode.operationCancelled ||
      UniversalBleErrorCode.pairingCancelled => BleErrorCode.operationCancelled,
      _ => BleErrorCode.unknown,
    };
  }

  BleAvailabilityState _toAvailabilityState(AvailabilityState state) {
    return switch (state) {
      AvailabilityState.unknown => BleAvailabilityState.unknown,
      AvailabilityState.resetting => BleAvailabilityState.resetting,
      AvailabilityState.unsupported => BleAvailabilityState.unsupported,
      AvailabilityState.unauthorized => BleAvailabilityState.unauthorized,
      AvailabilityState.poweredOff => BleAvailabilityState.poweredOff,
      AvailabilityState.poweredOn => BleAvailabilityState.poweredOn,
    };
  }

  BleNativeConnectionState _toNativeConnectionState(BleConnectionState state) {
    return switch (state) {
      BleConnectionState.connected => BleNativeConnectionState.connected,
      BleConnectionState.disconnected => BleNativeConnectionState.disconnected,
      BleConnectionState.connecting => BleNativeConnectionState.connecting,
      BleConnectionState.disconnecting =>
        BleNativeConnectionState.disconnecting,
    };
  }
}
