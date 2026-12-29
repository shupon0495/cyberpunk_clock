import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_device_info.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_standard_uuids.dart';
import 'package:cyberpunk_clock/models/ble/ble_timeouts.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/gatt/ble_device_info_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_ble_service.dart';

Uint8List _bytes(String value, {bool trailingNul = false}) {
  final encoded = utf8.encode(value);
  return Uint8List.fromList(trailingNul ? [...encoded, 0] : encoded);
}

void main() {
  late FakeBleService fakeService;
  late ProviderContainer container;

  const testTimeouts = BleTimeouts(
    discoverServices: Duration(seconds: 8),
    gattOperation: Duration(seconds: 3),
  );

  setUp(() {
    fakeService = FakeBleService();
    container = ProviderContainer(
      overrides: [
        bleServiceProvider.overrideWithValue(fakeService),
        bleTimeoutsProvider.overrideWithValue(testTimeouts),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await fakeService.dispose();
  });

  Future<void> connectDevice(String deviceId) async {
    await container.read(bleControllerProvider.notifier).connect(deviceId);
  }

  BleGattService buildFullDisService() {
    return BleGattService(
      uuid: '0000180a-0000-1000-8000-00805f9b34fb',
      characteristics: [
        BleGattCharacteristic(
          uuid: '00002a29-0000-1000-8000-00805f9b34fb',
          properties: const [BleCharacteristicProperty.read],
        ),
        BleGattCharacteristic(
          uuid: '00002a24-0000-1000-8000-00805f9b34fb',
          properties: const [BleCharacteristicProperty.read],
        ),
        BleGattCharacteristic(
          uuid: '00002a25-0000-1000-8000-00805f9b34fb',
          properties: const [BleCharacteristicProperty.read],
        ),
        BleGattCharacteristic(
          uuid: '00002a27-0000-1000-8000-00805f9b34fb',
          properties: const [BleCharacteristicProperty.read],
        ),
        BleGattCharacteristic(
          uuid: '00002a26-0000-1000-8000-00805f9b34fb',
          properties: const [BleCharacteristicProperty.read],
        ),
        BleGattCharacteristic(
          uuid: '00002a28-0000-1000-8000-00805f9b34fb',
          properties: const [BleCharacteristicProperty.read],
        ),
      ],
    );
  }

  test('returns null without GATT calls when disconnected', () async {
    final result = await container.read(bleDeviceInfoProvider.future);

    expect(result, isNull);
    expect(
      fakeService.callLog.where((c) => c.startsWith('discoverServices')),
      isEmpty,
    );
  });

  test('returns null when Device Information Service is not exposed', () async {
    await connectDevice('dev-1');
    fakeService.discoveredServices = [BleGattService(uuid: '180f')];

    final result = await container.read(bleDeviceInfoProvider.future);

    expect(result, isNull);
    expect(
      fakeService.lastDiscoverServicesTimeout,
      testTimeouts.discoverServices,
    );
  });

  test('reads all exposed standard DIS characteristics', () async {
    await connectDevice('dev-1');
    fakeService
      ..discoveredServices = [buildFullDisService()]
      ..readCharacteristicResults[BleStandardUuids.manufacturerName] = _bytes(
        'KEIKO Labs',
        trailingNul: true,
      )
      ..readCharacteristicResults[BleStandardUuids.modelNumber] = _bytes(
        '  KEIKO-MK1  ',
      )
      ..readCharacteristicResults[BleStandardUuids.serialNumber] = _bytes(
        'SN-0001',
      )
      ..readCharacteristicResults[BleStandardUuids.hardwareRevision] = _bytes(
        'HW-1.0',
      )
      ..readCharacteristicResults[BleStandardUuids.firmwareRevision] = _bytes(
        'FW-2.3.4',
        trailingNul: true,
      )
      ..readCharacteristicResults[BleStandardUuids.softwareRevision] = _bytes(
        'SW-0.9',
      );

    final result = await container.read(bleDeviceInfoProvider.future);

    expect(
      result,
      const BleDeviceInfo(
        manufacturerName: 'KEIKO Labs',
        modelNumber: 'KEIKO-MK1',
        serialNumber: 'SN-0001',
        hardwareRevision: 'HW-1.0',
        firmwareRevision: 'FW-2.3.4',
        softwareRevision: 'SW-0.9',
      ),
    );
    expect(
      fakeService.lastReadCharacteristicTimeout,
      testTimeouts.gattOperation,
    );
  });

  test(
    'reads only characteristics that are exposed and support read property',
    () async {
      await connectDevice('dev-1');
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180a',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a29',
                properties: const [BleCharacteristicProperty.read],
              ),
              BleGattCharacteristic(
                uuid: '2a24',
                properties: const [BleCharacteristicProperty.notify],
              ),
              BleGattCharacteristic(
                uuid: '2a26',
                properties: const [BleCharacteristicProperty.read],
              ),
            ],
          ),
        ]
        ..readCharacteristicResults['2a29'] = _bytes('KEIKO')
        ..readCharacteristicResults['2a26'] = _bytes('1.0.0');

      final result = await container.read(bleDeviceInfoProvider.future);

      expect(
        result,
        const BleDeviceInfo(
          manufacturerName: 'KEIKO',
          firmwareRevision: '1.0.0',
        ),
      );
      expect(
        fakeService.callLog.where((c) => c.startsWith('readCharacteristic')),
        [
          'readCharacteristic:dev-1:180a:2a29',
          'readCharacteristic:dev-1:180a:2a26',
        ],
      );
    },
  );

  test(
    'falls back to null per field on non-fatal characteristic read errors and '
    'continues reading remaining fields',
    () async {
      await connectDevice('dev-1');
      fakeService
        ..discoveredServices = [buildFullDisService()]
        ..readCharacteristicResults[BleStandardUuids.manufacturerName] = _bytes(
          'KEIKO',
        )
        ..readCharacteristicErrors[BleStandardUuids.modelNumber] =
            const BleException(
              code: BleErrorCode.readFailed,
              message: 'Read failed',
            )
        ..readCharacteristicErrors[BleStandardUuids.serialNumber] =
            const BleException(
              code: BleErrorCode.notSupported,
              message: 'Not supported',
            )
        ..readCharacteristicErrors[BleStandardUuids.hardwareRevision] =
            const BleException(
              code: BleErrorCode.characteristicNotFound,
              message: 'Not found',
            )
        ..readCharacteristicErrors[BleStandardUuids.firmwareRevision] =
            const BleException(
              code: BleErrorCode.operationTimeout,
              message: 'Timed out',
            )
        ..readCharacteristicResults[BleStandardUuids.softwareRevision] = _bytes(
          'SW-1.0',
        );

      final result = await container.read(bleDeviceInfoProvider.future);

      expect(
        result,
        const BleDeviceInfo(
          manufacturerName: 'KEIKO',
          softwareRevision: 'SW-1.0',
        ),
      );
    },
  );

  for (final fatalCode in [
    BleErrorCode.deviceDisconnected,
    BleErrorCode.bluetoothUnavailable,
    BleErrorCode.permissionDenied,
  ]) {
    test(
      'aborts and surfaces AsyncError on fatal error (${fatalCode.name})',
      () async {
        await connectDevice('dev-1');
        fakeService
          ..discoveredServices = [buildFullDisService()]
          ..readCharacteristicResults[BleStandardUuids.manufacturerName] =
              _bytes('KEIKO')
          ..readCharacteristicErrors[BleStandardUuids.modelNumber] =
              BleException(code: fatalCode, message: 'Fatal: ${fatalCode.name}')
          ..readCharacteristicResults[BleStandardUuids.serialNumber] = _bytes(
            'SHOULD-NOT-BE-READ',
          );

        await expectLater(
          container.read(bleDeviceInfoProvider.future),
          throwsA(
            BleException(code: fatalCode, message: 'Fatal: ${fatalCode.name}'),
          ),
        );

        expect(
          fakeService.callLog.where((c) => c.startsWith('readCharacteristic')),
          hasLength(2),
        );
      },
    );
  }

  test('surfaces AsyncError when discoverServices fails', () async {
    await connectDevice('dev-1');
    fakeService.discoverServicesError = const BleException(
      code: BleErrorCode.deviceDisconnected,
      message: 'Disconnected',
    );

    await expectLater(
      container.read(bleDeviceInfoProvider.future),
      throwsA(
        const BleException(
          code: BleErrorCode.deviceDisconnected,
          message: 'Disconnected',
        ),
      ),
    );
  });

  test(
    'terminates with operationTimeout when discoverServices never settles',
    () async {
      const shortTimeouts = BleTimeouts(
        discoverServices: Duration(milliseconds: 20),
        gattOperation: Duration(milliseconds: 20),
      );
      final timeoutContainer = ProviderContainer(
        overrides: [
          bleServiceProvider.overrideWithValue(fakeService),
          bleTimeoutsProvider.overrideWithValue(shortTimeouts),
        ],
      );
      addTearDown(timeoutContainer.dispose);
      await timeoutContainer
          .read(bleControllerProvider.notifier)
          .connect('dev-1');

      final discoverCompleter = Completer<void>();
      addTearDown(() {
        if (!discoverCompleter.isCompleted) discoverCompleter.complete();
      });
      fakeService.discoverServicesCompleter = discoverCompleter;

      final sub = timeoutContainer.listen(bleDeviceInfoProvider, (_, _) {});
      addTearDown(sub.close);

      await expectLater(
        timeoutContainer.read(bleDeviceInfoProvider.future),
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

  test('falls back to null on single characteristic read timeout and completes '
      'remaining reads', () async {
    const shortTimeouts = BleTimeouts(
      discoverServices: Duration(milliseconds: 20),
      gattOperation: Duration(milliseconds: 20),
    );
    final timeoutContainer = ProviderContainer(
      overrides: [
        bleServiceProvider.overrideWithValue(fakeService),
        bleTimeoutsProvider.overrideWithValue(shortTimeouts),
      ],
    );
    addTearDown(timeoutContainer.dispose);
    await timeoutContainer
        .read(bleControllerProvider.notifier)
        .connect('dev-1');

    final modelCompleter = Completer<void>();
    addTearDown(() {
      if (!modelCompleter.isCompleted) modelCompleter.complete();
    });
    fakeService
      ..discoveredServices = [buildFullDisService()]
      ..readCharacteristicResults[BleStandardUuids.manufacturerName] = _bytes(
        'KEIKO',
      )
      ..readCharacteristicCompleters[BleStandardUuids.modelNumber] =
          modelCompleter
      ..readCharacteristicResults[BleStandardUuids.serialNumber] = _bytes(
        'SN-01',
      )
      ..readCharacteristicResults[BleStandardUuids.hardwareRevision] = _bytes(
        'HW-1',
      )
      ..readCharacteristicResults[BleStandardUuids.firmwareRevision] = _bytes(
        'FW-1',
      )
      ..readCharacteristicResults[BleStandardUuids.softwareRevision] = _bytes(
        'SW-1',
      );

    final sub = timeoutContainer.listen(bleDeviceInfoProvider, (_, _) {});
    addTearDown(sub.close);

    final result = await timeoutContainer.read(bleDeviceInfoProvider.future);

    expect(
      result,
      const BleDeviceInfo(
        manufacturerName: 'KEIKO',
        serialNumber: 'SN-01',
        hardwareRevision: 'HW-1',
        firmwareRevision: 'FW-1',
        softwareRevision: 'SW-1',
      ),
    );
  });

  test(
    'stops subsequent reads when disposed while awaiting discoverServices or '
    'readCharacteristic',
    () async {
      await connectDevice('dev-1');
      fakeService.discoveredServices = [buildFullDisService()];

      Future<void> pumpMicrotasks() async {
        for (var i = 0; i < 6; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      // 1. Disposed while awaiting discoverServices
      final discoverCompleter = Completer<void>();
      fakeService.discoverServicesCompleter = discoverCompleter;
      final sub1 = container.listen(bleDeviceInfoProvider, (_, _) {});
      await pumpMicrotasks();
      sub1.close();
      await pumpMicrotasks();
      discoverCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where((c) => c.startsWith('readCharacteristic')),
        isEmpty,
      );

      // 2. Disposed while awaiting manufacturerName readCharacteristic
      final manufacturerCompleter = Completer<void>();
      fakeService
        ..discoverServicesCompleter = null
        ..readCharacteristicCompleters[BleStandardUuids.manufacturerName] =
            manufacturerCompleter
        ..readCharacteristicResults[BleStandardUuids.manufacturerName] = _bytes(
          'KEIKO',
        );
      final sub2 = container.listen(bleDeviceInfoProvider, (_, _) {});
      await pumpMicrotasks();
      sub2.close();
      await pumpMicrotasks();
      manufacturerCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where((c) => c.startsWith('readCharacteristic')),
        hasLength(1),
      );
    },
  );

  test('returns null again after disconnecting', () async {
    await connectDevice('dev-1');
    fakeService
      ..discoveredServices = [buildFullDisService()]
      ..readCharacteristicResults[BleStandardUuids.manufacturerName] = _bytes(
        'KEIKO',
      );

    final sub = container.listen(bleDeviceInfoProvider, (_, _) {});
    addTearDown(sub.close);

    final info = await container.read(bleDeviceInfoProvider.future);
    expect(info?.manufacturerName, 'KEIKO');

    fakeService.emitConnectionChange(
      const BleConnectionEvent(deviceId: 'dev-1', isConnected: false),
    );
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(Duration.zero);
    }

    expect(
      container.read(bleDeviceInfoProvider),
      const AsyncData<BleDeviceInfo?>(null),
    );
  });
}
