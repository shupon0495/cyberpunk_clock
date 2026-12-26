import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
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
  UniversalBleException? connectException;
  Stream<AvailabilityState>? availabilityStreamOverride;
  Stream<BleDevice>? scanStreamOverride;
  Stream<BleConnectionChange>? connectionChangeStreamOverride;

  @override
  Stream<AvailabilityState> get availabilityStream =>
      availabilityStreamOverride ?? super.availabilityStream;

  @override
  Stream<BleDevice> get scanStream => scanStreamOverride ?? super.scanStream;

  @override
  Stream<BleConnectionChange> connectionChangeStream(String deviceId) =>
      connectionChangeStreamOverride ?? super.connectionChangeStream(deviceId);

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
  }) async {
    if (connectException != null) {
      throw connectException!;
    }
  }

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
      'getAvailabilityState maps AvailabilityState to BleAvailabilityState',
      () async {
        fakePlatform.availabilityState = AvailabilityState.unauthorized;

        final state = await service.getAvailabilityState();

        expect(state, BleAvailabilityState.unauthorized);
      },
    );

    test('startScan throws BleException when Bluetooth is off', () async {
      fakePlatform.availabilityState = AvailabilityState.poweredOff;

      await expectLater(
        service.startScan(),
        throwsA(
          isA<BleException>().having(
            (e) => e.code,
            'code',
            'bluetoothNotAvailable',
          ),
        ),
      );
      expect(fakePlatform.startScanCallCount, 0);
    });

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

    test(
      'connectionChangeStream maps BleConnectionChange to BleConnectionEvent',
      () async {
        final futureEvent = service.connectionChangeStream('AA:BB').first;

        fakePlatform.updateConnection(
          'AA:BB',
          false,
          'Link lost',
          UniversalBleErrorCode.connectionTimeout,
        );

        final event = await futureEvent;
        expect(
          event,
          const BleConnectionEvent(
            deviceId: 'aa:bb',
            isConnected: false,
            errorMessage: 'Link lost',
            errorCode: 'connectionTimeout',
          ),
        );
      },
    );

    test('wraps UniversalBleException as BleException', () async {
      fakePlatform.connectException = UniversalBleException(
        code: UniversalBleErrorCode.connectionFailed,
        message: 'Failed to connect',
      );

      await expectLater(
        service.connect('aa:bb'),
        throwsA(
          const BleException(
            code: 'connectionFailed',
            message: 'Failed to connect',
          ),
        ),
      );
    });

    test(
      'availabilityStream maps AvailabilityState and wraps stream errors',
      () async {
        final controller = StreamController<AvailabilityState>();
        addTearDown(controller.close);
        fakePlatform.availabilityStreamOverride = controller.stream;

        final expectation = expectLater(
          service.availabilityStream,
          emitsInOrder([
            BleAvailabilityState.poweredOff,
            BleAvailabilityState.poweredOn,
            emitsError(
              const BleException(
                code: 'bluetoothNotAvailable',
                message: 'Adapter error',
              ),
            ),
          ]),
        );

        controller
          ..add(AvailabilityState.poweredOff)
          ..add(AvailabilityState.poweredOn)
          ..addError(
            UniversalBleException(
              code: UniversalBleErrorCode.bluetoothNotAvailable,
              message: 'Adapter error',
            ),
          );

        await expectation;
      },
    );

    test(
      'scanStream wraps UniversalBleException errors as BleException',
      () async {
        final controller = StreamController<BleDevice>();
        addTearDown(controller.close);
        fakePlatform.scanStreamOverride = controller.stream;

        final expectation = expectLater(
          service.scanStream,
          emitsError(
            const BleException(code: 'failed', message: 'Scan stream error'),
          ),
        );

        controller.addError(
          UniversalBleException(
            code: UniversalBleErrorCode.failed,
            message: 'Scan stream error',
          ),
        );

        await expectation;
      },
    );

    test(
      'connectionChangeStream wraps UniversalBleException as BleException',
      () async {
        final controller = StreamController<BleConnectionChange>();
        addTearDown(controller.close);
        fakePlatform.connectionChangeStreamOverride = controller.stream;

        final expectation = expectLater(
          service.connectionChangeStream('AA:BB'),
          emitsError(
            const BleException(
              code: 'connectionTimeout',
              message: 'Connection stream error',
            ),
          ),
        );

        controller.addError(
          UniversalBleException(
            code: UniversalBleErrorCode.connectionTimeout,
            message: 'Connection stream error',
          ),
        );

        await expectation;
      },
    );
  });
}
