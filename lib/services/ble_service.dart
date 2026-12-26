import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:universal_ble/universal_ble.dart' hide BleConnectionState;

class BleService {
  const new();

  Stream<BleAvailabilityState> get availabilityStream =>
      _guardStream(UniversalBle.availabilityStream.map(_toAvailabilityState));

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

  Future<void> ensurePermissions() => _guard(() async {
    final granted = await UniversalBle.hasPermissions();
    if (!granted) {
      await UniversalBle.requestPermissions();
    }
  });

  Future<BleAvailabilityState> getAvailabilityState() => _guard(() async {
    final state = await UniversalBle.getBluetoothAvailabilityState();
    return _toAvailabilityState(state);
  });

  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
  }) => _guard(() async {
    await ensurePermissions();

    final availability = await getAvailabilityState();
    if (availability != BleAvailabilityState.poweredOn) {
      throw BleException(
        code: UniversalBleErrorCode.bluetoothNotAvailable.name,
        message: 'Bluetooth is not powered on (${availability.name}).',
      );
    }

    final scanFilter = (serviceUuids != null && serviceUuids.isNotEmpty)
        ? ScanFilter(withServices: serviceUuids)
        : null;

    await UniversalBle.startScan(
      scanFilter: scanFilter,
      skipDuplicates: skipDuplicates,
    );
  });

  Future<void> stopScan() => _guard(UniversalBle.stopScan);

  Stream<BleConnectionEvent> connectionChangeStream(String deviceId) {
    return _guardStream(
      UniversalBle.connectionChangeStream(deviceId).map(
        (change) => BleConnectionEvent(
          deviceId: change.deviceId,
          isConnected: change.isConnected,
          errorMessage: change.error ?? change.errorCode?.name,
          errorCode: change.errorCode?.name,
        ),
      ),
    );
  }

  Future<void> connect(String deviceId) => _guard(() async {
    await ensurePermissions();
    await UniversalBle.connect(deviceId);
  });

  Future<void> disconnect(String deviceId) =>
      _guard(() => UniversalBle.disconnect(deviceId));

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on UniversalBleException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        BleException(code: error.code.name, message: error.message),
        stackTrace,
      );
    }
  }

  Stream<T> _guardStream<T>(Stream<T> stream) {
    return stream.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleData: (data, sink) => sink.add(data),
        handleError: (error, stackTrace, sink) {
          if (error is UniversalBleException) {
            sink.addError(
              BleException(code: error.code.name, message: error.message),
              stackTrace,
            );
            return;
          }
          sink.addError(error, stackTrace);
        },
      ),
    );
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
}
