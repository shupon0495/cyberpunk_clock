import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/services/ble_service.dart' as app_ble;
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_ble/universal_ble.dart';

class _FakeUniversalBlePlatform extends UniversalBlePlatform {
  bool permissionsGranted = true;
  int requestPermissionsCallCount = 0;
  AvailabilityState availabilityState = AvailabilityState.poweredOn;
  int startScanCallCount = 0;
  ScanFilter? lastScanFilter;

  @override
  Future<bool> hasPermissions({bool withAndroidFineLocation = false}) async {
    return permissionsGranted;
  }

  @override
  Future<void> requestPermissions({
    bool withAndroidFineLocation = false,
  }) async {
    requestPermissionsCallCount++;
  }

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async {
    return availabilityState;
  }

  @override
  Future<void> startScan({
    ScanFilter? scanFilter,
    PlatformConfig? platformConfig,
  }) async {
    startScanCallCount++;
    lastScanFilter = scanFilter;
  }

  @override
  Future<void> stopScan() async {}

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async {}

  @override
  Future<void> disconnect(String deviceId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeUniversalBlePlatform fakePlatform;
  late app_ble.BleService service;

  setUp(() {
    fakePlatform = _FakeUniversalBlePlatform();
    UniversalBle.setInstance(fakePlatform);
    service = const app_ble.BleService();
  });

  group('BleService', () {
    test('ensurePermissions does not request when already granted', () async {
      fakePlatform.permissionsGranted = true;

      await service.ensurePermissions();

      expect(fakePlatform.requestPermissionsCallCount, 0);
    });

    test('ensurePermissions requests permissions when not granted', () async {
      fakePlatform.permissionsGranted = false;

      await service.ensurePermissions();

      expect(fakePlatform.requestPermissionsCallCount, 1);
    });

    test(
      'startScan throws bluetoothNotAvailable when Bluetooth is off',
      () async {
        fakePlatform.availabilityState = AvailabilityState.poweredOff;

        await expectLater(
          service.startScan(),
          throwsA(
            isA<UniversalBleException>().having(
              (e) => e.code,
              'code',
              UniversalBleErrorCode.bluetoothNotAvailable,
            ),
          ),
        );
        expect(fakePlatform.startScanCallCount, 0);
      },
    );

    test(
      'startScan checks permissions and delegates to UniversalBle',
      () async {
        fakePlatform
          ..permissionsGranted = false
          ..availabilityState = AvailabilityState.poweredOn;

        await service.startScan(serviceUuids: const ['180f']);

        expect(fakePlatform.requestPermissionsCallCount, 1);
        expect(fakePlatform.startScanCallCount, 1);
        expect(fakePlatform.lastScanFilter?.withServices, ['180f']);
      },
    );

    test('scanStream maps BleDevice to BleScannedDevice', () async {
      final futureDevice = service.scanStream.first;

      fakePlatform.updateScanResult(
        BleDevice(
          deviceId: 'AA:BB:CC:DD:EE:FF',
          name: 'KEIKO',
          rssi: -58,
          services: const ['180f'],
        ),
      );

      final scanned = await futureDevice;
      expect(
        scanned,
        const BleScannedDevice(
          deviceId: 'aa:bb:cc:dd:ee:ff',
          name: 'KEIKO',
          rssi: -58,
          services: ['0000180f-0000-1000-8000-00805f9b34fb'],
        ),
      );
    });
  });
}
