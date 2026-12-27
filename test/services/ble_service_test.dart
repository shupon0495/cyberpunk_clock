import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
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
  });
}
