import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:universal_ble/universal_ble.dart' hide BleConnectionState;

class BleService {
  const new();

  Stream<AvailabilityState> get availabilityStream =>
      UniversalBle.availabilityStream;

  Stream<BleScannedDevice> get scanStream => UniversalBle.scanStream.map(
    (device) => BleScannedDevice(
      deviceId: device.deviceId,
      name: device.name,
      rssi: device.rssi,
      services: List<String>.unmodifiable(device.services),
    ),
  );

  Future<void> ensurePermissions() async {
    final granted = await UniversalBle.hasPermissions();
    if (!granted) {
      await UniversalBle.requestPermissions();
    }
  }

  Future<AvailabilityState> getAvailabilityState() {
    return UniversalBle.getBluetoothAvailabilityState();
  }

  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
  }) async {
    await ensurePermissions();

    final availability = await getAvailabilityState();
    if (availability != AvailabilityState.poweredOn) {
      throw UniversalBleException(
        code: UniversalBleErrorCode.bluetoothNotAvailable,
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
  }

  Future<void> stopScan() {
    return UniversalBle.stopScan();
  }

  Stream<BleConnectionChange> connectionChangeStream(String deviceId) {
    return UniversalBle.connectionChangeStream(deviceId);
  }

  Future<void> connect(String deviceId) async {
    await ensurePermissions();
    await UniversalBle.connect(deviceId);
  }

  Future<void> disconnect(String deviceId) {
    return UniversalBle.disconnect(deviceId);
  }
}
