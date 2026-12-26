import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/services/ble_service.dart';

class FakeBleService implements BleService {
  new({this.initialAvailability = BleAvailabilityState.poweredOn});

  BleAvailabilityState initialAvailability;

  final availabilityController =
      StreamController<BleAvailabilityState>.broadcast();
  final scanController = StreamController<BleScannedDevice>.broadcast();
  final Map<String, StreamController<BleConnectionEvent>>
  _connectionControllers = {};

  int startScanCallCount = 0;
  int stopScanCallCount = 0;
  final List<String> connectedDeviceIds = [];
  final List<String> disconnectedDeviceIds = [];
  List<String>? lastServiceUuids;
  bool? lastSkipDuplicates;

  Exception? startScanError;
  Exception? stopScanError;
  Exception? connectError;
  Exception? disconnectError;
  Completer<void>? startScanCompleter;
  final List<Completer<void>> startScanCompleters = [];
  Completer<void>? stopScanCompleter;
  Completer<void>? connectCompleter;
  Completer<void>? disconnectCompleter;
  final Map<String, Completer<void>> connectCompleters = {};
  final Map<String, Exception> connectErrors = {};

  @override
  Stream<BleAvailabilityState> get availabilityStream =>
      availabilityController.stream;

  @override
  Stream<BleScannedDevice> get scanStream => scanController.stream;

  @override
  Future<void> ensurePermissions() async {}

  @override
  Future<BleAvailabilityState> getAvailabilityState() async {
    return initialAvailability;
  }

  @override
  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
  }) async {
    startScanCallCount++;
    lastServiceUuids = serviceUuids;
    lastSkipDuplicates = skipDuplicates;
    if (startScanCompleters.isNotEmpty) {
      await startScanCompleters.removeAt(0).future;
    } else if (startScanCompleter != null) {
      await startScanCompleter!.future;
    }
    if (startScanError != null) {
      throw startScanError!;
    }
  }

  @override
  Future<void> stopScan() async {
    stopScanCallCount++;
    if (stopScanCompleter != null) {
      await stopScanCompleter!.future;
    }
    if (stopScanError != null) {
      throw stopScanError!;
    }
  }

  @override
  Stream<BleConnectionEvent> connectionChangeStream(String deviceId) {
    return _connectionControllers
        .putIfAbsent(deviceId, StreamController<BleConnectionEvent>.broadcast)
        .stream;
  }

  @override
  Future<void> connect(String deviceId) async {
    connectedDeviceIds.add(deviceId);
    final completer = connectCompleters[deviceId] ?? connectCompleter;
    if (completer != null) {
      await completer.future;
    }
    final error = connectErrors[deviceId] ?? connectError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> disconnect(String deviceId) async {
    disconnectedDeviceIds.add(deviceId);
    if (disconnectCompleter != null) {
      await disconnectCompleter!.future;
    }
    if (disconnectError != null) {
      throw disconnectError!;
    }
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
    _connectionControllers
        .putIfAbsent(
          event.deviceId,
          StreamController<BleConnectionEvent>.broadcast,
        )
        .add(event);
  }

  void emitConnectionError(String deviceId, Object error) {
    _connectionControllers
        .putIfAbsent(deviceId, StreamController<BleConnectionEvent>.broadcast)
        .addError(error);
  }

  Future<void> dispose() async {
    await availabilityController.close();
    await scanController.close();
    for (final controller in _connectionControllers.values) {
      await controller.close();
    }
    _connectionControllers.clear();
  }
}
