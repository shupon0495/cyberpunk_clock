import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_scan_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/ble_scan_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

      fakeService.startScanError = const BleException(
        code: 'bluetoothNotAvailable',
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

  test('stops native scan when startScan finishes after disposal', () async {
    final startCompleter = Completer<void>();
    fakeService.startScanCompleter = startCompleter;

    final sub = container.listen(bleScanProvider, (_, _) {});
    final startFuture = container.read(bleScanProvider.notifier).startScan();
    await Future<void>.delayed(Duration.zero);

    sub.close();
    container.dispose();
    expect(fakeService.stopScanCallCount, 0);

    startCompleter.complete();
    await startFuture;
    await Future<void>.delayed(Duration.zero);

    expect(fakeService.stopScanCallCount, 1);
  });

  test('stops native scan when startScan finishes after stopScan', () async {
    final startCompleter = Completer<void>();
    fakeService.startScanCompleter = startCompleter;

    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    final notifier = container.read(bleScanProvider.notifier);
    final startFuture = notifier.startScan();
    await Future<void>.delayed(Duration.zero);

    await notifier.stopScan();
    expect(container.read(bleScanProvider).isScanning, isFalse);

    startCompleter.complete();
    await startFuture;

    expect(fakeService.stopScanCallCount, 1);
    expect(container.read(bleScanProvider).isScanning, isFalse);
    expect(container.read(bleScanProvider).hasScanned, isFalse);
  });

  test('allows retrying stopScan after stopScan throws', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});
    addTearDown(sub.close);

    final notifier = container.read(bleScanProvider.notifier);
    await notifier.startScan();

    fakeService.stopScanError = const BleException(
      code: 'failed',
      message: 'Stop failed',
    );
    await notifier.stopScan();

    final failedState = container.read(bleScanProvider);
    expect(failedState.isScanning, isFalse);
    expect(failedState.errorMessage, 'Stop failed');
    expect(fakeService.stopScanCallCount, 1);

    fakeService.stopScanError = null;
    await notifier.stopScan();

    final retriedState = container.read(bleScanProvider);
    expect(retriedState.isScanning, isFalse);
    expect(retriedState.errorMessage, isNull);
    expect(fakeService.stopScanCallCount, 2);
  });

  test('attempts stopScan on dispose if previous stopScan failed', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});

    final notifier = container.read(bleScanProvider.notifier);
    await notifier.startScan();

    fakeService.stopScanError = const BleException(
      code: 'failed',
      message: 'Stop failed',
    );
    await notifier.stopScan();
    expect(fakeService.stopScanCallCount, 1);

    fakeService.stopScanError = null;
    sub.close();
    container.dispose();
    await Future<void>.delayed(Duration.zero);

    expect(fakeService.stopScanCallCount, 2);
  });

  test(
    'does not let superseded startScan cleanup stop a restarted scan',
    () async {
      final firstStartCompleter = Completer<void>();
      fakeService.startScanCompleters.add(firstStartCompleter);

      final sub = container.listen(bleScanProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(bleScanProvider.notifier);
      final firstStart = notifier.startScan();
      await Future<void>.delayed(Duration.zero);

      await notifier.stopScan();
      expect(container.read(bleScanProvider).isScanning, isFalse);

      // Restart scan while the first startScan is still pending.
      final secondStart = notifier.startScan();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(bleScanProvider).isScanning, isTrue);

      // Finish the superseded first startScan.
      firstStartCompleter.complete();
      await firstStart;
      await secondStart;

      // The first startScan should have been cleaned up once before the second
      // scan started, leaving the second scan active.
      expect(fakeService.startScanCallCount, 2);
      expect(fakeService.stopScanCallCount, 1);
      final state = container.read(bleScanProvider);
      expect(state.isScanning, isTrue);
      expect(state.hasScanned, isTrue);
      expect(state.errorMessage, isNull);

      fakeService.emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO-1'),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(bleScanProvider).devices, hasLength(1));
    },
  );

  test('serializes startScan after an in-flight stopScan completes', () async {
    final sub = container.listen(bleScanProvider, (_, _) {});

    final notifier = container.read(bleScanProvider.notifier);
    await notifier.startScan();

    final stopCompleter = Completer<void>();
    fakeService.stopScanCompleter = stopCompleter;

    final stopFuture = notifier.stopScan();
    await Future<void>.delayed(Duration.zero);

    // Start a new scan while native stopScan is still in-flight.
    final restartFuture = notifier.startScan();
    await Future<void>.delayed(Duration.zero);
    expect(fakeService.startScanCallCount, 1);

    stopCompleter.complete();
    fakeService.stopScanCompleter = null;
    await stopFuture;
    await restartFuture;

    expect(fakeService.startScanCallCount, 2);
    expect(fakeService.stopScanCallCount, 1);
    final state = container.read(bleScanProvider);
    expect(state.isScanning, isTrue);
    expect(state.hasScanned, isTrue);

    // Disposing must still stop the restarted native scan.
    sub.close();
    container.dispose();
    await Future<void>.delayed(Duration.zero);

    expect(fakeService.stopScanCallCount, 2);
  });

  test(
    'does not stop recreated provider scan when disposed start finishes',
    () async {
      final firstStartCompleter = Completer<void>();
      fakeService.startScanCompleters.add(firstStartCompleter);

      final sub1 = container.listen(bleScanProvider, (_, _) {});
      final firstStart = container.read(bleScanProvider.notifier).startScan();
      await Future<void>.delayed(Duration.zero);

      // Dispose the first BleScan instance while its startScan is pending.
      sub1.close();
      await Future<void>.delayed(Duration.zero);

      // Revisit the screen: a new BleScan instance starts scanning.
      final sub2 = container.listen(bleScanProvider, (_, _) {});
      addTearDown(sub2.close);
      final secondStart = container.read(bleScanProvider.notifier).startScan();
      await Future<void>.delayed(Duration.zero);

      // Complete the disposed instance's startScan.
      firstStartCompleter.complete();
      await firstStart;
      await secondStart;

      expect(fakeService.startScanCallCount, 2);
      expect(fakeService.stopScanCallCount, 1);
      final state = container.read(bleScanProvider);
      expect(state.isScanning, isTrue);
      expect(state.hasScanned, isTrue);

      fakeService.emitScanDevice(
        const BleScannedDevice(deviceId: 'aa:bb', name: 'KEIKO-1'),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(bleScanProvider).devices, hasLength(1));
    },
  );

  test(
    'reconciles isScanning to false when stopScan is called twice concurrently',
    () async {
      final sub = container.listen(bleScanProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(bleScanProvider.notifier);
      await notifier.startScan();

      final stopCompleter = Completer<void>();
      fakeService.stopScanCompleter = stopCompleter;

      final firstStop = notifier.stopScan();
      await Future<void>.delayed(Duration.zero);
      final secondStop = notifier.stopScan();
      await Future<void>.delayed(Duration.zero);

      stopCompleter.complete();
      fakeService.stopScanCompleter = null;
      await firstStop;
      await secondStop;

      expect(fakeService.stopScanCallCount, 1);
      final state = container.read(bleScanProvider);
      expect(state.isScanning, isFalse);
      expect(state.errorMessage, isNull);
    },
  );
}
