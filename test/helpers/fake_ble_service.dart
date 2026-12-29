import 'dart:async';
import 'dart:typed_data';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_native_connection_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/services/ble_service.dart';

class FakeBleService implements BleService {
  new({
    this.initialAvailability = BleAvailabilityState.poweredOn,
    this.autoUpdateNativeState = true,
  });

  BleAvailabilityState initialAvailability;
  bool autoUpdateNativeState;

  final availabilityController =
      StreamController<BleAvailabilityState>.broadcast();
  final scanController = StreamController<BleScannedDevice>.broadcast();
  final Map<String, StreamController<BleConnectionEvent>>
  _connectionControllers = {};
  final Map<String, StreamController<Uint8List>>
  _characteristicValueControllers = {};

  final List<String> callLog = [];

  int ensurePermissionsCallCount = 0;
  int getAvailabilityStateCallCount = 0;
  int isScanningCallCount = 0;
  int getConnectionStateCallCount = 0;
  int startScanCallCount = 0;
  int stopScanCallCount = 0;
  final List<String> connectedDeviceIds = [];
  final List<String> disconnectedDeviceIds = [];

  List<String>? lastServiceUuids;
  bool? lastSkipDuplicates;
  Duration? lastAvailabilityTimeout;
  Duration? lastIsScanningTimeout;
  Duration? lastGetConnectionStateTimeout;
  Duration? lastStartScanTimeout;
  Duration? lastStopScanTimeout;
  Duration? lastConnectTimeout;
  Duration? lastDisconnectTimeout;

  bool nativeIsScanning = false;
  final List<Object> isScanningResults = [];
  final Map<String, BleNativeConnectionState> nativeConnectionStates = {};
  final List<Object> getConnectionStateResults = [];
  bool disconnectLeavesConnected = false;

  Object? ensurePermissionsError;
  Object? getAvailabilityStateError;
  Object? isScanningError;
  Object? getConnectionStateError;
  Object? startScanError;
  Object? stopScanError;
  Object? connectError;
  Object? disconnectError;
  Object? discoverServicesError;
  Object? readCharacteristicError;
  Object? writeCharacteristicError;
  Object? subscribeNotificationsError;
  Object? subscribeIndicationsError;
  Object? unsubscribeCharacteristicError;

  List<BleGattService> discoveredServices = const [];
  Uint8List readCharacteristicResult = Uint8List(0);
  final List<Uint8List> writtenValues = [];

  Completer<void>? ensurePermissionsCompleter;
  Completer<void>? getAvailabilityStateCompleter;
  Completer<void>? isScanningCompleter;
  Completer<void>? getConnectionStateCompleter;
  Completer<void>? startScanCompleter;
  final List<Completer<void>> startScanCompleters = [];
  Completer<void>? stopScanCompleter;
  final List<Completer<void>> stopScanCompleters = [];
  Completer<void>? connectCompleter;
  Completer<void>? disconnectCompleter;
  final List<Completer<void>> disconnectCompleters = [];
  final Map<String, Completer<void>> connectCompleters = {};
  final Map<String, Object> connectErrors = {};
  final List<Object> stopScanErrors = [];

  @override
  Stream<BleAvailabilityState> get availabilityStream =>
      availabilityController.stream;

  @override
  Stream<BleScannedDevice> get scanStream => scanController.stream;

  @override
  Stream<BleConnectionEvent> connectionChangeStream(String deviceId) {
    return _connectionControllers
        .putIfAbsent(
          deviceId.toLowerCase(),
          StreamController<BleConnectionEvent>.broadcast,
        )
        .stream;
  }

  @override
  Future<void> ensurePermissions() async {
    ensurePermissionsCallCount++;
    callLog.add('ensurePermissions');
    if (ensurePermissionsCompleter != null) {
      await ensurePermissionsCompleter!.future;
    }
    final error = ensurePermissionsError;
    if (error != null) {
      _throwObject(error);
    }
  }

  @override
  Future<BleAvailabilityState> getAvailabilityState({Duration? timeout}) {
    getAvailabilityStateCallCount++;
    lastAvailabilityTimeout = timeout;
    callLog.add('getAvailabilityState');
    return _runWithTimeout(() async {
      if (getAvailabilityStateCompleter != null) {
        await getAvailabilityStateCompleter!.future;
      }
      final error = getAvailabilityStateError;
      if (error != null) {
        _throwObject(error);
      }
      return initialAvailability;
    }, timeout: timeout);
  }

  @override
  Future<bool> isScanning({Duration? timeout}) {
    isScanningCallCount++;
    lastIsScanningTimeout = timeout;
    callLog.add('isScanning');
    return _runWithTimeout(() async {
      if (isScanningCompleter != null) {
        await isScanningCompleter!.future;
      }
      if (isScanningResults.isNotEmpty) {
        final next = isScanningResults.removeAt(0);
        if (next is bool) return next;
        _throwObject(next);
      }
      final error = isScanningError;
      if (error != null) {
        _throwObject(error);
      }
      return nativeIsScanning;
    }, timeout: timeout);
  }

  @override
  Future<BleNativeConnectionState> getConnectionState(
    String deviceId, {
    Duration? timeout,
  }) {
    getConnectionStateCallCount++;
    lastGetConnectionStateTimeout = timeout;
    callLog.add('getConnectionState:$deviceId');
    return _runWithTimeout(() async {
      if (getConnectionStateCompleter != null) {
        await getConnectionStateCompleter!.future;
      }
      if (getConnectionStateResults.isNotEmpty) {
        final next = getConnectionStateResults.removeAt(0);
        if (next is BleNativeConnectionState) return next;
        _throwObject(next);
      }
      final error = getConnectionStateError;
      if (error != null) {
        _throwObject(error);
      }
      return nativeConnectionStates[deviceId.toLowerCase()] ??
          BleNativeConnectionState.disconnected;
    }, timeout: timeout);
  }

  @override
  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
    Duration? timeout,
  }) async {
    startScanCallCount++;
    lastServiceUuids = serviceUuids;
    lastSkipDuplicates = skipDuplicates;
    lastStartScanTimeout = timeout;
    callLog.add('startScan');
    await _runWithTimeout(() async {
      if (startScanCompleters.isNotEmpty) {
        await startScanCompleters.removeAt(0).future;
      } else if (startScanCompleter != null) {
        await startScanCompleter!.future;
      }
      final error = startScanError;
      if (error != null) {
        _throwObject(error);
      }
      if (autoUpdateNativeState) {
        nativeIsScanning = true;
      }
    }, timeout: timeout);
  }

  @override
  Future<void> stopScan({Duration? timeout}) async {
    stopScanCallCount++;
    lastStopScanTimeout = timeout;
    callLog.add('stopScan');
    await _runWithTimeout(() async {
      if (stopScanCompleters.isNotEmpty) {
        await stopScanCompleters.removeAt(0).future;
      } else if (stopScanCompleter != null) {
        await stopScanCompleter!.future;
      }
      if (stopScanErrors.isNotEmpty) {
        _throwObject(stopScanErrors.removeAt(0));
      }
      final error = stopScanError;
      if (error != null) {
        _throwObject(error);
      }
      if (autoUpdateNativeState) {
        nativeIsScanning = false;
      }
    }, timeout: timeout);
  }

  @override
  Future<void> connect(String deviceId, {Duration? timeout}) async {
    connectedDeviceIds.add(deviceId);
    lastConnectTimeout = timeout;
    callLog.add('connect:$deviceId');
    await _runWithTimeout(
      () async {
        final completer = connectCompleters[deviceId] ?? connectCompleter;
        if (completer != null) {
          await completer.future;
        }
        final error = connectErrors[deviceId] ?? connectError;
        if (error != null) {
          _throwObject(error);
        }
        if (autoUpdateNativeState) {
          nativeConnectionStates[deviceId.toLowerCase()] =
              BleNativeConnectionState.connected;
        }
      },
      timeout: timeout,
      timeoutErrorCode: BleErrorCode.connectionTimeout,
    );
  }

  @override
  Future<void> disconnect(String deviceId, {Duration? timeout}) async {
    disconnectedDeviceIds.add(deviceId);
    lastDisconnectTimeout = timeout;
    callLog.add('disconnect:$deviceId');
    await _runWithTimeout(() async {
      if (disconnectCompleters.isNotEmpty) {
        await disconnectCompleters.removeAt(0).future;
      } else if (disconnectCompleter != null) {
        await disconnectCompleter!.future;
      }
      final error = disconnectError;
      if (error != null) {
        _throwObject(error);
      }
      if (autoUpdateNativeState && !disconnectLeavesConnected) {
        nativeConnectionStates[deviceId.toLowerCase()] =
            BleNativeConnectionState.disconnected;
      }
    }, timeout: timeout);
  }

  @override
  Future<List<BleGattService>> discoverServices(
    String deviceId, {
    Duration? timeout,
  }) {
    callLog.add('discoverServices:$deviceId');
    return _runWithTimeout(() async {
      final error = discoverServicesError;
      if (error != null) {
        _throwObject(error);
      }
      return List<BleGattService>.unmodifiable(discoveredServices);
    }, timeout: timeout);
  }

  @override
  Future<Uint8List> readCharacteristic(
    String deviceId,
    String serviceUuid,
    String characteristicUuid, {
    Duration? timeout,
  }) {
    callLog.add(
      'readCharacteristic:$deviceId:$serviceUuid:$characteristicUuid',
    );
    return _runWithTimeout(() async {
      final error = readCharacteristicError;
      if (error != null) {
        _throwObject(error);
      }
      return readCharacteristicResult;
    }, timeout: timeout);
  }

  @override
  Future<void> writeCharacteristic(
    String deviceId,
    String serviceUuid,
    String characteristicUuid,
    Uint8List value, {
    bool withoutResponse = false,
    Duration? timeout,
  }) async {
    callLog.add(
      'writeCharacteristic:$deviceId:$serviceUuid:$characteristicUuid:'
      'withoutResponse=$withoutResponse',
    );
    await _runWithTimeout(() async {
      final error = writeCharacteristicError;
      if (error != null) {
        _throwObject(error);
      }
      writtenValues.add(Uint8List.fromList(value));
    }, timeout: timeout);
  }

  @override
  Future<void> subscribeNotifications(
    String deviceId,
    String serviceUuid,
    String characteristicUuid, {
    Duration? timeout,
  }) async {
    callLog.add(
      'subscribeNotifications:$deviceId:$serviceUuid:$characteristicUuid',
    );
    await _runWithTimeout(() async {
      final error = subscribeNotificationsError;
      if (error != null) {
        _throwObject(error);
      }
    }, timeout: timeout);
  }

  @override
  Future<void> subscribeIndications(
    String deviceId,
    String serviceUuid,
    String characteristicUuid, {
    Duration? timeout,
  }) async {
    callLog.add(
      'subscribeIndications:$deviceId:$serviceUuid:$characteristicUuid',
    );
    await _runWithTimeout(() async {
      final error = subscribeIndicationsError;
      if (error != null) {
        _throwObject(error);
      }
    }, timeout: timeout);
  }

  @override
  Future<void> unsubscribeCharacteristic(
    String deviceId,
    String serviceUuid,
    String characteristicUuid, {
    Duration? timeout,
  }) async {
    callLog.add(
      'unsubscribeCharacteristic:$deviceId:$serviceUuid:$characteristicUuid',
    );
    await _runWithTimeout(() async {
      final error = unsubscribeCharacteristicError;
      if (error != null) {
        _throwObject(error);
      }
    }, timeout: timeout);
  }

  @override
  Stream<Uint8List> characteristicValueStream(
    String deviceId,
    String characteristicUuid, {
    String? serviceUuid,
  }) {
    final key = _characteristicKey(
      deviceId,
      characteristicUuid,
      serviceUuid: serviceUuid,
    );
    return _characteristicValueControllers
        .putIfAbsent(key, StreamController<Uint8List>.broadcast)
        .stream;
  }

  void emitCharacteristicValue(
    String deviceId,
    String characteristicUuid,
    Uint8List value, {
    String? serviceUuid,
  }) {
    final key = _characteristicKey(
      deviceId,
      characteristicUuid,
      serviceUuid: serviceUuid,
    );
    _characteristicValueControllers
        .putIfAbsent(key, StreamController<Uint8List>.broadcast)
        .add(value);
  }

  String _characteristicKey(
    String deviceId,
    String characteristicUuid, {
    String? serviceUuid,
  }) {
    return '${deviceId.toLowerCase()}|'
        '${serviceUuid?.toLowerCase() ?? ''}|'
        '${characteristicUuid.toLowerCase()}';
  }

  void emitAvailability(BleAvailabilityState state) {
    availabilityController.add(state);
  }

  void emitScanDevice(BleScannedDevice device) {
    scanController.add(device);
  }

  void emitScanError(Object error) {
    scanController.addError(error);
  }

  void emitConnectionChange(BleConnectionEvent event) {
    final key = event.deviceId.toLowerCase();
    if (autoUpdateNativeState) {
      nativeConnectionStates[key] = event.isConnected
          ? BleNativeConnectionState.connected
          : BleNativeConnectionState.disconnected;
    }
    _connectionControllers
        .putIfAbsent(key, StreamController<BleConnectionEvent>.broadcast)
        .add(event);
  }

  void emitConnectionError(String deviceId, Object error) {
    _connectionControllers
        .putIfAbsent(
          deviceId.toLowerCase(),
          StreamController<BleConnectionEvent>.broadcast,
        )
        .addError(error);
  }

  Future<void> dispose() async {
    await availabilityController.close();
    await scanController.close();
    for (final controller in _connectionControllers.values) {
      await controller.close();
    }
    _connectionControllers.clear();
    for (final controller in _characteristicValueControllers.values) {
      await controller.close();
    }
    _characteristicValueControllers.clear();
  }

  Future<T> _runWithTimeout<T>(
    Future<T> Function() action, {
    Duration? timeout,
    BleErrorCode timeoutErrorCode = BleErrorCode.operationTimeout,
  }) async {
    final future = action();
    if (timeout == null) {
      return await future;
    }
    try {
      return await future.timeout(timeout);
    } on TimeoutException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        BleException(
          code: timeoutErrorCode,
          message: error.message ?? 'BLE operation timed out.',
        ),
        stackTrace,
      );
    }
  }

  Never _throwObject(Object error) {
    if (error is Exception) throw error;
    if (error is Error) throw error;
    throw Exception(error.toString());
  }
}
