import 'package:cyberpunk_clock/models/ble/ble_scan_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/ble_scan_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_ble/universal_ble.dart'
    show UniversalBleErrorCode, UniversalBleException;

import '../../helpers/fake_ble_service.dart';

void main() {
  late FakeBleService fakeService;
  late ProviderContainer container;

  setUp(() {
    fakeService = FakeBleService();
    container = ProviderContainer(
      overrides: [bleServiceProvider.overrideWithValue(fakeService)],
    );
  });

  tearDown(() async {
    container.dispose();
    await fakeService.dispose();
  });

  test('starts with initial empty scan state', () {
    final state = container.read(bleScanProvider);
    expect(state, const BleScanState());
    expect(state.devices, isEmpty);
    expect(state.isScanning, isFalse);
    expect(state.hasScanned, isFalse);
    expect(state.errorMessage, isNull);
  });

  test('startScan sets isScanning and hasScanned to true', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    await container
        .read(bleScanProvider.notifier)
        .startScan(serviceUuids: const ['180f'], skipDuplicates: true);

    final state = container.read(bleScanProvider);
    expect(state.isScanning, isTrue);
    expect(state.hasScanned, isTrue);
    expect(state.errorMessage, isNull);
    expect(fakeService.startScanCallCount, 1);
    expect(fakeService.lastServiceUuids, ['180f']);
    expect(fakeService.lastSkipDuplicates, isTrue);
  });

  test('adds discovered devices and updates existing device by id', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    await container.read(bleScanProvider.notifier).startScan();

    fakeService
      ..emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO-1', rssi: -70),
      )
      ..emitScanDevice(
        const BleScannedDevice(deviceId: 'cc:dd', name: 'KEIKO-2', rssi: -80),
      )
      ..emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO-1', rssi: -55),
      );
    await Future<void>.delayed(Duration.zero);

    final devices = container.read(bleScanProvider).devices;
    expect(devices, hasLength(2));
    expect(devices[0].deviceId, 'aa:bb');
    expect(devices[0].rssi, -55);
    expect(devices[1].deviceId, 'cc:dd');
  });

  test('ignores duplicate startScan while already scanning', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    final notifier = container.read(bleScanProvider.notifier);
    await notifier.startScan();
    await notifier.startScan();

    expect(fakeService.startScanCallCount, 1);
  });

  test('stopScan stops scanning while preserving hasScanned', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    final notifier = container.read(bleScanProvider.notifier);
    await notifier.startScan();
    await notifier.stopScan();

    final state = container.read(bleScanProvider);
    expect(state.isScanning, isFalse);
    expect(state.hasScanned, isTrue);
    expect(state.devices, isEmpty);
    expect(fakeService.stopScanCallCount, 1);
  });

  test('clear resets devices, hasScanned, and errorMessage', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    final notifier = container.read(bleScanProvider.notifier);
    await notifier.startScan();
    fakeService.emitScanDevice(
      const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO-1'),
    );
    await Future<void>.delayed(Duration.zero);
    await notifier.stopScan();

    notifier.clear();

    final state = container.read(bleScanProvider);
    expect(state.devices, isEmpty);
    expect(state.hasScanned, isFalse);
    expect(state.errorMessage, isNull);
  });

  test(
    'records error and keeps hasScanned false when startScan throws',
    () async {
      final sub = container.listen(bleScanProvider, (_, _) {});
      addTearDown(sub.close);

      fakeService.startScanError = UniversalBleException(
        code: UniversalBleErrorCode.bluetoothNotAvailable,
        message: 'Bluetooth is off',
      );

      await container.read(bleScanProvider.notifier).startScan();

      final state = container.read(bleScanProvider);
      expect(state.isScanning, isFalse);
      expect(state.hasScanned, isFalse);
      expect(state.errorMessage, 'Bluetooth is off');
    },
  );

  test('records error when scanStream emits an error', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    await container.read(bleScanProvider.notifier).startScan();
    fakeService.emitScanError(StateError('stream failed'));
    await Future<void>.delayed(Duration.zero);

    final state = container.read(bleScanProvider);
    expect(state.isScanning, isFalse);
    expect(state.errorMessage, contains('stream failed'));
  });

  test('calls stopScan when container is disposed while scanning', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});

    await container.read(bleScanProvider.notifier).startScan();
    expect(fakeService.stopScanCallCount, 0);

    sub.close();
    container.dispose();
    await Future<void>.delayed(Duration.zero);

    expect(fakeService.stopScanCallCount, 1);
  });
}
