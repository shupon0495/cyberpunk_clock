import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/providers/ble/derived/connected_registered_device_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/registry/registered_devices_provider.dart';
import 'package:cyberpunk_clock/providers/di/shared_preferences_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ble_service.dart';

void main() {
  group('connectedRegisteredDeviceProvider', () {
    late FakeBleService fakeBleService;
    late SharedPreferences preferences;
    late ProviderContainer container;

    setUp(() async {
      fakeBleService = FakeBleService();
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      container = ProviderContainer(
        overrides: [
          bleServiceProvider.overrideWithValue(fakeBleService),
          sharedPreferencesProvider.overrideWithValue(preferences),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await fakeBleService.dispose();
    });

    test('returns null while idle or connecting', () async {
      final devicesController = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      await devicesController.register(deviceId: 'AA:BB:01', name: 'Desk');

      expect(container.read(connectedRegisteredDeviceProvider), isNull);

      final connectCompleter = Completer<void>();
      fakeBleService.connectCompleter = connectCompleter;

      final connectFuture = container
          .read(bleControllerProvider.notifier)
          .connect('aa:bb:01');
      await Future<void>.delayed(Duration.zero);

      expect(container.read(bleControllerProvider).phase, BlePhase.connecting);
      expect(container.read(connectedRegisteredDeviceProvider), isNull);

      connectCompleter.complete();
      await connectFuture;

      expect(container.read(bleControllerProvider).phase, BlePhase.connected);
      expect(
        container.read(connectedRegisteredDeviceProvider),
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Desk'),
      );
    });

    test('reacts to register, rename, remove, and disconnect', () async {
      final values = <RegisteredDevice?>[];
      final sub = container.listen(
        connectedRegisteredDeviceProvider,
        (_, next) => values.add(next),
        fireImmediately: true,
      );
      addTearDown(sub.close);

      final bleController = container.read(bleControllerProvider.notifier);
      final devicesController = container.read(
        registeredDevicesControllerProvider.notifier,
      );

      // Connect to an unregistered device -> still null
      await bleController.connect('  AA:BB:01  ');
      expect(container.read(connectedRegisteredDeviceProvider), isNull);

      // Register connected device -> derived provider emits it
      await devicesController.register(
        deviceId: 'aa:bb:01',
        name: 'Desk Clock',
      );
      expect(
        container.read(connectedRegisteredDeviceProvider),
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Desk Clock'),
      );

      // Register & modify an unrelated device -> connected device stays intact
      await devicesController.register(deviceId: 'cc:dd:02', name: 'Kitchen');
      expect(
        container.read(connectedRegisteredDeviceProvider),
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Desk Clock'),
      );

      // Rename connected device -> derived provider emits updated name
      await devicesController.rename('AA:BB:01', 'Cyber Clock');
      expect(
        container.read(connectedRegisteredDeviceProvider),
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Cyber Clock'),
      );

      // Remove connected device -> derived provider emits null
      await devicesController.remove('aa:bb:01');
      expect(container.read(connectedRegisteredDeviceProvider), isNull);

      // Re-register while still connected -> emits again
      await devicesController.register(
        deviceId: 'aa:bb:01',
        name: 'Back Again',
      );
      expect(
        container.read(connectedRegisteredDeviceProvider),
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Back Again'),
      );

      // Disconnect -> emits null
      await bleController.disconnect();
      expect(container.read(connectedRegisteredDeviceProvider), isNull);

      expect(values, [
        null,
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Desk Clock'),
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Cyber Clock'),
        null,
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Back Again'),
        null,
      ]);
    });
  });
}
