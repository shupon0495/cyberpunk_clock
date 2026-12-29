import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_native_connection_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/services/ble_service.dart' as app_ble;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_ble/universal_ble.dart';

class _FakeUniversalBlePlatform extends UniversalBlePlatform {
  bool permissionsGranted = true;
  int hasPermissionsCallCount = 0;
  int requestPermissionsCallCount = 0;
  Object? requestPermissionsError;

  AvailabilityState availabilityState = AvailabilityState.poweredOn;
  int getAvailabilityCallCount = 0;
  Completer<void>? availabilityCompleter;

  bool scanningState = false;
  Completer<void>? isScanningCompleter;

  BleConnectionState connectionState = BleConnectionState.disconnected;
  Completer<void>? getConnectionStateCompleter;

  int startScanCallCount = 0;
  ScanFilter? lastScanFilter;
  Completer<void>? startScanCompleter;
  Object? startScanError;

  int stopScanCallCount = 0;
  Completer<void>? stopScanCompleter;
  Object? stopScanError;

  int connectCallCount = 0;
  Object? connectException;
  Completer<void>? connectCompleter;
  bool emitConnectedOnConnect = true;

  int disconnectCallCount = 0;
  Completer<void>? disconnectCompleter;

  List<BleService> discoveredServices = const [];
  Completer<void>? discoverServicesCompleter;
  Object? discoverServicesError;
  int discoverServicesCallCount = 0;

  Uint8List readValueResult = Uint8List(0);
  Completer<void>? readValueCompleter;
  Object? readValueError;
  String? lastReadService;
  String? lastReadCharacteristic;

  Completer<void>? writeValueCompleter;
  Object? writeValueError;
  String? lastWriteService;
  String? lastWriteCharacteristic;
  Uint8List? lastWriteValue;
  BleOutputProperty? lastWriteOutputProperty;

  Completer<void>? setNotifiableCompleter;
  Object? setNotifiableError;
  String? lastNotifiableService;
  String? lastNotifiableCharacteristic;
  BleInputProperty? lastNotifiableInputProperty;

  Stream<AvailabilityState>? availabilityStreamOverride;
  Stream<BleDevice>? scanStreamOverride;
  Stream<BleConnectionChange>? connectionChangeStreamOverride;
  Stream<Uint8List>? characteristicValueStreamOverride;

  @override
  Stream<AvailabilityState> get availabilityStream =>
      availabilityStreamOverride ?? super.availabilityStream;

  @override
  Stream<BleDevice> get scanStream => scanStreamOverride ?? super.scanStream;

  @override
  Stream<BleConnectionChange> connectionChangeStream(String deviceId) =>
      connectionChangeStreamOverride ?? super.connectionChangeStream(deviceId);

  @override
  Stream<Uint8List> characteristicValueStream(
    String deviceId,
    String characteristicId, {
    String? serviceId,
  }) =>
      characteristicValueStreamOverride ??
      super.characteristicValueStream(
        deviceId,
        characteristicId,
        serviceId: serviceId,
      );

  @override
  Future<bool> hasPermissions({bool withAndroidFineLocation = false}) async {
    hasPermissionsCallCount++;
    return permissionsGranted;
  }

  @override
  Future<void> requestPermissions({
    bool withAndroidFineLocation = false,
  }) async {
    requestPermissionsCallCount++;
    final error = requestPermissionsError;
    if (error != null) {
      _throwObject(error);
    }
  }

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async {
    getAvailabilityCallCount++;
    if (availabilityCompleter != null) {
      await availabilityCompleter!.future;
    }
    return availabilityState;
  }

  @override
  Future<bool> isScanning() async {
    if (isScanningCompleter != null) {
      await isScanningCompleter!.future;
    }
    return scanningState;
  }

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async {
    if (getConnectionStateCompleter != null) {
      await getConnectionStateCompleter!.future;
    }
    return connectionState;
  }

  @override
  Future<void> startScan({
    ScanFilter? scanFilter,
    PlatformConfig? platformConfig,
  }) async {
    startScanCallCount++;
    lastScanFilter = scanFilter;
    if (startScanCompleter != null) {
      await startScanCompleter!.future;
    }
    final error = startScanError;
    if (error != null) {
      _throwObject(error);
    }
  }

  @override
  Future<void> stopScan() async {
    stopScanCallCount++;
    if (stopScanCompleter != null) {
      await stopScanCompleter!.future;
    }
    final error = stopScanError;
    if (error != null) {
      _throwObject(error);
    }
  }

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async {
    connectCallCount++;
    if (connectCompleter != null) {
      await connectCompleter!.future;
    }
    final error = connectException;
    if (error != null) {
      _throwObject(error);
    }
    if (emitConnectedOnConnect) {
      updateConnection(deviceId, true);
    }
  }

  @override
  Future<void> disconnect(String deviceId) async {
    disconnectCallCount++;
    if (disconnectCompleter != null) {
      await disconnectCompleter!.future;
    }
    updateConnection(deviceId, false);
  }

  @override
  Future<List<BleService>> discoverServices(
    String deviceId,
    bool withDescriptors, {
    DiscoverServicesPlatformConfig? platformConfig,
  }) async {
    discoverServicesCallCount++;
    if (discoverServicesCompleter != null) {
      await discoverServicesCompleter!.future;
    }
    final error = discoverServicesError;
    if (error != null) {
      _throwObject(error);
    }
    return discoveredServices;
  }

  @override
  Future<Uint8List> readValue(
    String deviceId,
    String service,
    String characteristic, {
    Duration? timeout,
  }) async {
    lastReadService = service;
    lastReadCharacteristic = characteristic;
    if (readValueCompleter != null) {
      await readValueCompleter!.future;
    }
    final error = readValueError;
    if (error != null) {
      _throwObject(error);
    }
    return readValueResult;
  }

  @override
  Future<void> writeValue(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
    BleOutputProperty bleOutputProperty,
  ) async {
    lastWriteService = service;
    lastWriteCharacteristic = characteristic;
    lastWriteValue = value;
    lastWriteOutputProperty = bleOutputProperty;
    if (writeValueCompleter != null) {
      await writeValueCompleter!.future;
    }
    final error = writeValueError;
    if (error != null) {
      _throwObject(error);
    }
  }

  @override
  Future<void> setNotifiable(
    String deviceId,
    String service,
    String characteristic,
    BleInputProperty bleInputProperty,
  ) async {
    lastNotifiableService = service;
    lastNotifiableCharacteristic = characteristic;
    lastNotifiableInputProperty = bleInputProperty;
    if (setNotifiableCompleter != null) {
      await setNotifiableCompleter!.future;
    }
    final error = setNotifiableError;
    if (error != null) {
      _throwObject(error);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  Never _throwObject(Object error) {
    if (error is Exception) throw error;
    if (error is Error) throw error;
    throw Exception(error.toString());
  }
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
      'ensurePermissions converts PlatformException to permissionDenied',
      () async {
        fakePlatform
          ..permissionsGranted = false
          ..requestPermissionsError = PlatformException(
            code: 'bluetooth_unauthorized',
            message: 'Permission denied',
          );

        await expectLater(
          service.ensurePermissions(),
          throwsA(
            const BleException(
              code: BleErrorCode.permissionDenied,
              message: 'Permission denied',
            ),
          ),
        );
      },
    );

    test(
      'getAvailabilityState maps AvailabilityState to BleAvailabilityState',
      () async {
        fakePlatform.availabilityState = AvailabilityState.unauthorized;

        final state = await service.getAvailabilityState();

        expect(state, BleAvailabilityState.unauthorized);
      },
    );

    test(
      'getAvailabilityState converts TimeoutException to operationTimeout',
      () async {
        final completer = Completer<void>();
        addTearDown(completer.complete);
        fakePlatform.availabilityCompleter = completer;

        await expectLater(
          service.getAvailabilityState(
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );
      },
    );

    test('isScanning delegates and applies timeout', () async {
      fakePlatform.scanningState = true;
      expect(await service.isScanning(), isTrue);

      final completer = Completer<void>();
      addTearDown(completer.complete);
      fakePlatform.isScanningCompleter = completer;

      await expectLater(
        service.isScanning(timeout: const Duration(milliseconds: 20)),
        throwsA(
          isA<BleException>().having(
            (e) => e.code,
            'code',
            BleErrorCode.operationTimeout,
          ),
        ),
      );
    });

    test('getConnectionState maps all native states', () async {
      final mapping = {
        BleConnectionState.connected: BleNativeConnectionState.connected,
        BleConnectionState.disconnected: BleNativeConnectionState.disconnected,
        BleConnectionState.connecting: BleNativeConnectionState.connecting,
        BleConnectionState.disconnecting:
            BleNativeConnectionState.disconnecting,
      };

      for (final entry in mapping.entries) {
        fakePlatform.connectionState = entry.key;
        expect(await service.getConnectionState('aa:bb'), entry.value);
      }
    });

    test(
      'getConnectionState converts TimeoutException to operationTimeout',
      () async {
        final completer = Completer<void>();
        addTearDown(completer.complete);
        fakePlatform.getConnectionStateCompleter = completer;

        await expectLater(
          service.getConnectionState(
            'aa:bb',
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );
      },
    );

    test(
      'startScan does not check permissions or availability internally',
      () async {
        fakePlatform
          ..permissionsGranted = false
          ..availabilityState = AvailabilityState.poweredOff;

        await service.startScan(serviceUuids: const ['180f']);

        expect(fakePlatform.hasPermissionsCallCount, 0);
        expect(fakePlatform.requestPermissionsCallCount, 0);
        expect(fakePlatform.getAvailabilityCallCount, 0);
        expect(fakePlatform.startScanCallCount, 1);
        expect(fakePlatform.lastScanFilter?.withServices, ['180f']);
      },
    );

    test('startScan converts timeout to operationTimeout', () async {
      final completer = Completer<void>();
      addTearDown(completer.complete);
      fakePlatform.startScanCompleter = completer;

      await expectLater(
        service.startScan(timeout: const Duration(milliseconds: 20)),
        throwsA(
          isA<BleException>().having(
            (e) => e.code,
            'code',
            BleErrorCode.operationTimeout,
          ),
        ),
      );
    });

    test('stopScan converts timeout to operationTimeout', () async {
      final completer = Completer<void>();
      addTearDown(completer.complete);
      fakePlatform.stopScanCompleter = completer;

      await expectLater(
        service.stopScan(timeout: const Duration(milliseconds: 20)),
        throwsA(
          isA<BleException>().having(
            (e) => e.code,
            'code',
            BleErrorCode.operationTimeout,
          ),
        ),
      );
    });

    test(
      'connect does not check permissions internally and succeeds',
      () async {
        fakePlatform.permissionsGranted = false;

        await service.connect('aa:bb');

        expect(fakePlatform.hasPermissionsCallCount, 0);
        expect(fakePlatform.requestPermissionsCallCount, 0);
        expect(fakePlatform.connectCallCount, 1);
      },
    );

    test('connect converts timeout to connectionTimeout', () async {
      fakePlatform.emitConnectedOnConnect = false;

      await expectLater(
        service.connect('aa:bb', timeout: const Duration(milliseconds: 20)),
        throwsA(
          isA<BleException>().having(
            (e) => e.code,
            'code',
            BleErrorCode.connectionTimeout,
          ),
        ),
      );
    });

    test('disconnect converts timeout to operationTimeout', () async {
      final completer = Completer<void>();
      addTearDown(completer.complete);
      fakePlatform.disconnectCompleter = completer;

      await expectLater(
        service.disconnect('aa:bb', timeout: const Duration(milliseconds: 20)),
        throwsA(
          isA<BleException>().having(
            (e) => e.code,
            'code',
            BleErrorCode.operationTimeout,
          ),
        ),
      );
    });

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
            errorCode: BleErrorCode.connectionTimeout,
          ),
        );
      },
    );

    test(
      'wraps UniversalBleException and PlatformException as BleException',
      () async {
        fakePlatform.connectException = UniversalBleException(
          code: UniversalBleErrorCode.connectionFailed,
          message: 'Failed to connect',
        );

        await expectLater(
          service.connect('aa:bb'),
          throwsA(
            const BleException(
              code: BleErrorCode.connectionFailed,
              message: 'Failed to connect',
            ),
          ),
        );

        fakePlatform.connectException = PlatformException(
          code: 'device_disconnected',
          message: 'Dropped',
        );

        await expectLater(
          service.connect('aa:bb'),
          throwsA(
            const BleException(
              code: BleErrorCode.deviceDisconnected,
              message: 'Dropped',
            ),
          ),
        );

        fakePlatform.startScanError = StateError('boom');

        await expectLater(
          service.startScan(),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.unknown,
            ),
          ),
        );
      },
    );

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
                code: BleErrorCode.bluetoothUnavailable,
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

    test('scanStream wraps PlatformException and arbitrary errors', () async {
      final controller = StreamController<BleDevice>();
      addTearDown(controller.close);
      fakePlatform.scanStreamOverride = controller.stream;

      final expectation = expectLater(
        service.scanStream,
        emitsInOrder([
          emitsError(
            const BleException(
              code: BleErrorCode.scanFailed,
              message: 'Scan failed',
            ),
          ),
          emitsError(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.unknown,
            ),
          ),
        ]),
      );

      controller
        ..addError(
          PlatformException(
            code: 'scan_failed_internal_error',
            message: 'Scan failed',
          ),
        )
        ..addError(StateError('unexpected'));

      await expectation;
    });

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
              code: BleErrorCode.connectionTimeout,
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

    group('GATT operations', () {
      test(
        'discoverServices maps services, characteristics, and all properties',
        () async {
          fakePlatform.discoveredServices = [
            BleService('180F', [
              BleCharacteristic('2A19', CharacteristicProperty.values, []),
            ]),
          ];

          final services = await service.discoverServices('aa:bb');

          expect(fakePlatform.discoverServicesCallCount, 1);
          expect(services, [
            BleGattService(
              uuid: '0000180f-0000-1000-8000-00805f9b34fb',
              characteristics: [
                BleGattCharacteristic(
                  uuid: '00002a19-0000-1000-8000-00805f9b34fb',
                  properties: BleCharacteristicProperty.values,
                ),
              ],
            ),
          ]);
          expect(
            () => services.add(BleGattService(uuid: '180a')),
            throwsUnsupportedError,
          );
        },
      );

      test(
        'discoverServices handles empty service list and empty characteristics',
        () async {
          fakePlatform.discoveredServices = const [];
          expect(await service.discoverServices('aa:bb'), isEmpty);

          fakePlatform.discoveredServices = [BleService('180a', const [])];
          expect(await service.discoverServices('aa:bb'), [
            BleGattService(uuid: '0000180a-0000-1000-8000-00805f9b34fb'),
          ]);
        },
      );

      test('discoverServices converts timeout to operationTimeout', () async {
        final completer = Completer<void>();
        addTearDown(completer.complete);
        fakePlatform.discoverServicesCompleter = completer;

        await expectLater(
          service.discoverServices(
            'aa:bb',
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );
      });

      test('readCharacteristic returns value and converts timeout', () async {
        fakePlatform.readValueResult = Uint8List.fromList([85]);

        final value = await service.readCharacteristic('aa:bb', '180f', '2a19');

        expect(value, Uint8List.fromList([85]));
        expect(
          fakePlatform.lastReadService,
          '0000180f-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastReadCharacteristic,
          '00002a19-0000-1000-8000-00805f9b34fb',
        );

        final completer = Completer<void>();
        addTearDown(completer.complete);
        fakePlatform.readValueCompleter = completer;

        await expectLater(
          service.readCharacteristic(
            'aa:bb',
            '180f',
            '2a19',
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );
      });

      test('writeCharacteristic delegates withResponse/withoutResponse and '
          'converts timeout', () async {
        final payload = Uint8List.fromList([1, 2, 3]);

        await service.writeCharacteristic('aa:bb', '180f', '2a19', payload);
        expect(
          fakePlatform.lastWriteService,
          '0000180f-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastWriteCharacteristic,
          '00002a19-0000-1000-8000-00805f9b34fb',
        );
        expect(fakePlatform.lastWriteValue, payload);
        expect(
          fakePlatform.lastWriteOutputProperty,
          BleOutputProperty.withResponse,
        );

        await service.writeCharacteristic(
          'aa:bb',
          '180f',
          '2a19',
          payload,
          withoutResponse: true,
        );
        expect(
          fakePlatform.lastWriteOutputProperty,
          BleOutputProperty.withoutResponse,
        );

        final completer = Completer<void>();
        addTearDown(completer.complete);
        fakePlatform.writeValueCompleter = completer;

        await expectLater(
          service.writeCharacteristic(
            'aa:bb',
            '180f',
            '2a19',
            payload,
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );
      });

      test('subscribeNotifications, subscribeIndications, and '
          'unsubscribeCharacteristic delegate input properties and handle '
          'timeout', () async {
        await service.subscribeNotifications('aa:bb', '180f', '2a19');
        expect(
          fakePlatform.lastNotifiableService,
          '0000180f-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastNotifiableCharacteristic,
          '00002a19-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastNotifiableInputProperty,
          BleInputProperty.notification,
        );

        await service.subscribeIndications('aa:bb', '180a', '2a29');
        expect(
          fakePlatform.lastNotifiableService,
          '0000180a-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastNotifiableCharacteristic,
          '00002a29-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastNotifiableInputProperty,
          BleInputProperty.indication,
        );

        await service.unsubscribeCharacteristic('aa:bb', '180f', '2a19');
        expect(
          fakePlatform.lastNotifiableService,
          '0000180f-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastNotifiableCharacteristic,
          '00002a19-0000-1000-8000-00805f9b34fb',
        );
        expect(
          fakePlatform.lastNotifiableInputProperty,
          BleInputProperty.disabled,
        );

        final notifyCompleter = Completer<void>();
        addTearDown(notifyCompleter.complete);
        fakePlatform.setNotifiableCompleter = notifyCompleter;

        await expectLater(
          service.subscribeNotifications(
            'aa:bb',
            '180f',
            '2a19',
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );

        final indicateCompleter = Completer<void>();
        addTearDown(indicateCompleter.complete);
        fakePlatform.setNotifiableCompleter = indicateCompleter;

        await expectLater(
          service.subscribeIndications(
            'aa:bb',
            '180f',
            '2a19',
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );

        final unsubscribeCompleter = Completer<void>();
        addTearDown(unsubscribeCompleter.complete);
        fakePlatform.setNotifiableCompleter = unsubscribeCompleter;

        await expectLater(
          service.unsubscribeCharacteristic(
            'aa:bb',
            '180f',
            '2a19',
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.operationTimeout,
            ),
          ),
        );
      });

      test('characteristicValueStream emits matching values and filters by '
          'serviceUuid', () async {
        final futureValues = service
            .characteristicValueStream('AA:BB', '2A19', serviceUuid: '180F')
            .take(1)
            .toList();

        fakePlatform
          ..updateCharacteristicValue(
            'AA:BB',
            '2A19',
            Uint8List.fromList([10]),
            null,
            serviceId: '180A',
          )
          ..updateCharacteristicValue(
            'AA:BB',
            '2A19',
            Uint8List.fromList([92]),
            null,
            serviceId: '180F',
          );

        expect(await futureValues, [
          Uint8List.fromList([92]),
        ]);
      });

      test('characteristicValueStream without serviceUuid emits values for '
          'target device across services and ignores other devices', () async {
        final futureValues = service
            .characteristicValueStream('AA:BB', '2A19')
            .take(2)
            .toList();

        fakePlatform
          ..updateCharacteristicValue(
            'CC:DD',
            '2A19',
            Uint8List.fromList([1]),
            null,
            serviceId: '180F',
          )
          ..updateCharacteristicValue(
            'AA:BB',
            '2A19',
            Uint8List.fromList([50]),
            null,
            serviceId: '180A',
          )
          ..updateCharacteristicValue(
            'AA:BB',
            '2A19',
            Uint8List.fromList([80]),
            null,
            serviceId: '180F',
          );

        expect(await futureValues, [
          Uint8List.fromList([50]),
          Uint8List.fromList([80]),
        ]);
      });

      test('characteristicValueStream wraps stream errors and invalid UUID '
          'FormatException as BleException', () async {
        final controller = StreamController<Uint8List>();
        addTearDown(controller.close);
        fakePlatform.characteristicValueStreamOverride = controller.stream;

        final streamExpectation = expectLater(
          service.characteristicValueStream('aa:bb', '2a19'),
          emitsError(
            const BleException(
              code: BleErrorCode.readFailed,
              message: 'Notify error',
            ),
          ),
        );

        controller.addError(
          UniversalBleException(
            code: UniversalBleErrorCode.readFailed,
            message: 'Notify error',
          ),
        );

        await streamExpectation;

        fakePlatform.characteristicValueStreamOverride = null;

        await expectLater(
          service.characteristicValueStream('aa:bb', 'not-a-uuid'),
          emitsError(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.invalidArgument,
            ),
          ),
        );

        await expectLater(
          service.characteristicValueStream(
            'aa:bb',
            '2a19',
            serviceUuid: 'not-a-uuid',
          ),
          emitsError(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.invalidArgument,
            ),
          ),
        );
      });

      test('converts exceptions in discoverServices, writeCharacteristic, and '
          'subscription methods to BleException', () async {
        fakePlatform.discoverServicesError = UniversalBleException(
          code: UniversalBleErrorCode.deviceDisconnected,
          message: 'Disconnected during discovery',
        );
        await expectLater(
          service.discoverServices('aa:bb'),
          throwsA(
            const BleException(
              code: BleErrorCode.deviceDisconnected,
              message: 'Disconnected during discovery',
            ),
          ),
        );
        fakePlatform
          ..discoverServicesError = null
          ..writeValueError = UniversalBleException(
            code: UniversalBleErrorCode.invalidAttributeLength,
            message: 'Payload exceeds 512 bytes',
          );
        await expectLater(
          service.writeCharacteristic(
            'aa:bb',
            '180f',
            '2a19',
            Uint8List.fromList([1, 2]),
          ),
          throwsA(
            const BleException(
              code: BleErrorCode.invalidArgument,
              message: 'Payload exceeds 512 bytes',
            ),
          ),
        );

        fakePlatform
          ..writeValueError = null
          ..setNotifiableError = UniversalBleException(
            code: UniversalBleErrorCode.characteristicDoesNotSupportNotify,
            message: 'Notify not supported',
          );
        await expectLater(
          service.subscribeNotifications('aa:bb', '180f', '2a19'),
          throwsA(
            const BleException(
              code: BleErrorCode.notSupported,
              message: 'Notify not supported',
            ),
          ),
        );

        fakePlatform.setNotifiableError = UniversalBleException(
          code: UniversalBleErrorCode.characteristicDoesNotSupportIndicate,
          message: 'Indicate not supported',
        );
        await expectLater(
          service.subscribeIndications('aa:bb', '180f', '2a19'),
          throwsA(
            const BleException(
              code: BleErrorCode.notSupported,
              message: 'Indicate not supported',
            ),
          ),
        );

        fakePlatform.setNotifiableError = PlatformException(
          code: 'characteristic_not_found',
          message: 'Characteristic missing',
        );
        await expectLater(
          service.unsubscribeCharacteristic('aa:bb', '180f', '2a19'),
          throwsA(
            const BleException(
              code: BleErrorCode.characteristicNotFound,
              message: 'Characteristic missing',
            ),
          ),
        );
        fakePlatform.setNotifiableError = null;
      });

      test('maps GATT error codes and FormatException properly', () async {
        final cases = <UniversalBleErrorCode, BleErrorCode>{
          UniversalBleErrorCode.serviceNotFound: BleErrorCode.serviceNotFound,
          UniversalBleErrorCode.characteristicNotFound:
              BleErrorCode.characteristicNotFound,
          UniversalBleErrorCode.notSupported: BleErrorCode.notSupported,
          UniversalBleErrorCode.notImplemented: BleErrorCode.notSupported,
          UniversalBleErrorCode.operationNotSupported:
              BleErrorCode.notSupported,
          UniversalBleErrorCode.characteristicDoesNotSupportRead:
              BleErrorCode.notSupported,
          UniversalBleErrorCode.characteristicDoesNotSupportWrite:
              BleErrorCode.notSupported,
          UniversalBleErrorCode
                  .characteristicDoesNotSupportWriteWithoutResponse:
              BleErrorCode.notSupported,
          UniversalBleErrorCode.characteristicDoesNotSupportNotify:
              BleErrorCode.notSupported,
          UniversalBleErrorCode.characteristicDoesNotSupportIndicate:
              BleErrorCode.notSupported,
          UniversalBleErrorCode.readFailed: BleErrorCode.readFailed,
          UniversalBleErrorCode.readNotPermitted: BleErrorCode.readFailed,
          UniversalBleErrorCode.writeFailed: BleErrorCode.writeFailed,
          UniversalBleErrorCode.writeNotPermitted: BleErrorCode.writeFailed,
          UniversalBleErrorCode.writeRequestBusy: BleErrorCode.writeFailed,
          UniversalBleErrorCode.illegalArgument: BleErrorCode.invalidArgument,
          UniversalBleErrorCode.invalidServiceUuid:
              BleErrorCode.invalidArgument,
          UniversalBleErrorCode.invalidCharacteristicUuid:
              BleErrorCode.invalidArgument,
          UniversalBleErrorCode.invalidOffset: BleErrorCode.invalidArgument,
          UniversalBleErrorCode.invalidAttributeLength:
              BleErrorCode.invalidArgument,
          UniversalBleErrorCode.invalidPdu: BleErrorCode.invalidArgument,
          UniversalBleErrorCode.invalidHandle: BleErrorCode.invalidArgument,
          UniversalBleErrorCode.invalidAction: BleErrorCode.invalidArgument,
        };

        for (final entry in cases.entries) {
          fakePlatform.readValueError = UniversalBleException(
            code: entry.key,
            message: 'err-${entry.key.name}',
          );

          await expectLater(
            service.readCharacteristic('aa:bb', '180f', '2a19'),
            throwsA(
              BleException(code: entry.value, message: 'err-${entry.key.name}'),
            ),
          );
        }

        fakePlatform.readValueError = PlatformException(
          code: 'service_not_found',
          message: 'Missing service',
        );
        await expectLater(
          service.readCharacteristic('aa:bb', '180f', '2a19'),
          throwsA(
            const BleException(
              code: BleErrorCode.serviceNotFound,
              message: 'Missing service',
            ),
          ),
        );

        fakePlatform.readValueError = null;
        await expectLater(
          service.readCharacteristic('aa:bb', 'invalid-uuid', '2a19'),
          throwsA(
            isA<BleException>().having(
              (e) => e.code,
              'code',
              BleErrorCode.invalidArgument,
            ),
          ),
        );
      });
    });
  });
}
