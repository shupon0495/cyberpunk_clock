import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/services/ble_service.dart';
import 'package:universal_ble/universal_ble.dart'
    show AvailabilityState, BleConnectionChange;

class FakeBleService implements BleService {
  new({this.initialAvailability = AvailabilityState.poweredOn});

  AvailabilityState initialAvailability;

  final availabilityController =
      StreamController<AvailabilityState>.broadcast();
  final scanController = StreamController<BleScannedDevice>.broadcast();
  final Map<String, StreamController<BleConnectionChange>>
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
  Completer<void>? connectCompleter;
  Completer<void>? disconnectCompleter;

  @override
  Stream<AvailabilityState> get availabilityStream =>
      availabilityController.stream;

  @override
  Stream<BleScannedDevice> get scanStream => scanController.stream;

  @override
  Future<void> ensurePermissions() async {}

  @override
  Future<AvailabilityState> getAvailabilityState() async {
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
    if (startScanError != null) {
      throw startScanError!;
    }
  }

  @override
  Future<void> stopScan() async {
    stopScanCallCount++;
    if (stopScanError != null) {
      throw stopScanError!;
    }
  }

  @override
  Stream<BleConnectionChange> connectionChangeStream(String deviceId) {
    return _connectionControllers
        .putIfAbsent(deviceId, StreamController<BleConnectionChange>.broadcast)
        .stream;
  }

  @override
  Future<void> connect(String deviceId) async {
    connectedDeviceIds.add(deviceId);
    if (connectCompleter != null) {
      await connectCompleter!.future;
    }
    if (connectError != null) {
      throw connectError!;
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

  void emitAvailability(AvailabilityState state) {
    availabilityController.add(state);
  }

  void emitScanDevice(BleScannedDevice device) {
    scanController.add(device);
  }

  void emitScanError(Object error) {
    scanController.addError(error);
  }

  void emitConnectionChange(BleConnectionChange change) {
    _connectionControllers
        .putIfAbsent(
          change.deviceId,
          StreamController<BleConnectionChange>.broadcast,
        )
        .add(change);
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
