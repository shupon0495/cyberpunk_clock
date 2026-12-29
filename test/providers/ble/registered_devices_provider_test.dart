import 'dart:async';

import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/providers/ble/di/registered_devices_repository_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/registry/registered_devices_provider.dart';
import 'package:cyberpunk_clock/providers/di/shared_preferences_provider.dart';
import 'package:cyberpunk_clock/repositories/ble/registered_devices_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRegisteredDevicesRepository implements RegisteredDevicesRepository {
  new({List<RegisteredDevice>? initial, this.onSave})
    : _stored = List<RegisteredDevice>.of(initial ?? const []);

  List<RegisteredDevice> _stored;
  Future<void> Function(List<RegisteredDevice> devices)? onSave;
  int saveCallCount = 0;

  @override
  List<RegisteredDevice> load() => List<RegisteredDevice>.unmodifiable(_stored);

  @override
  Future<void> save(List<RegisteredDevice> devices) async {
    saveCallCount++;
    if (onSave != null) {
      await onSave!(devices);
    }
    _stored = List<RegisteredDevice>.of(devices);
  }
}

void main() {
  group('RegisteredDevicesController', () {
    test('loads saved devices from SharedPreferences as AsyncData', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = RegisteredDevicesRepository(preferences);
      await repository.save([
        RegisteredDevice(deviceId: 'aa:01', name: 'Desk'),
      ]);

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(container.dispose);

      final state = container.read(registeredDevicesControllerProvider);
      expect(state, isA<AsyncData<List<RegisteredDevice>>>());
      expect(state.requireValue, [
        RegisteredDevice(deviceId: 'aa:01', name: 'Desk'),
      ]);
    });

    test('register adds new device and persists across reload', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      final result = await controller.register(
        deviceId: '  AA:BB:01 ',
        name: '  Desk Clock ',
      );

      expect(result, const RegisteredDeviceUpdateResult.success());
      expect(container.read(registeredDevicesControllerProvider).requireValue, [
        RegisteredDevice(deviceId: 'aa:bb:01', name: 'Desk Clock'),
      ]);

      final reloadedContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(reloadedContainer.dispose);
      expect(
        reloadedContainer
            .read(registeredDevicesControllerProvider)
            .requireValue,
        [RegisteredDevice(deviceId: 'aa:bb:01', name: 'Desk Clock')],
      );
    });

    test('register upserts existing deviceId preserving list order', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      await controller.register(deviceId: 'dev-1', name: 'First');
      await controller.register(deviceId: 'dev-2', name: 'Second');
      final upsertResult = await controller.register(
        deviceId: '  DEV-1 ',
        name: 'First Renamed',
      );

      expect(upsertResult, const RegisteredDeviceUpdateResult.success());
      expect(container.read(registeredDevicesControllerProvider).requireValue, [
        RegisteredDevice(deviceId: 'dev-1', name: 'First Renamed'),
        RegisteredDevice(deviceId: 'dev-2', name: 'Second'),
      ]);
    });

    test('register rejects invalid deviceId or name without saving', () async {
      final fakeRepo = _FakeRegisteredDevicesRepository();
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );

      final emptyIdResult = await controller.register(
        deviceId: '   ',
        name: 'Clock',
      );
      expect(emptyIdResult.isSuccess, isFalse);
      expect(
        emptyIdResult.error?.code,
        RegisteredDeviceErrorCode.invalidDeviceId,
      );

      final emptyNameResult = await controller.register(
        deviceId: 'dev-1',
        name: '   ',
      );
      expect(emptyNameResult.isSuccess, isFalse);
      expect(
        emptyNameResult.error?.code,
        RegisteredDeviceErrorCode.invalidName,
      );

      expect(fakeRepo.saveCallCount, 0);
      expect(
        container.read(registeredDevicesControllerProvider).requireValue,
        isEmpty,
      );
    });

    test(
      'rename updates existing device preserving order and persists',
      () async {
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        );
        addTearDown(container.dispose);

        final controller = container.read(
          registeredDevicesControllerProvider.notifier,
        );
        await controller.register(deviceId: 'dev-1', name: 'First');
        await controller.register(deviceId: 'dev-2', name: 'Second');

        final result = await controller.rename('  DEV-1  ', '  Office  ');
        expect(result, const RegisteredDeviceUpdateResult.success());
        expect(
          container.read(registeredDevicesControllerProvider).requireValue,
          [
            RegisteredDevice(deviceId: 'dev-1', name: 'Office'),
            RegisteredDevice(deviceId: 'dev-2', name: 'Second'),
          ],
        );

        final reloadedContainer = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        );
        addTearDown(reloadedContainer.dispose);
        expect(
          reloadedContainer
              .read(registeredDevicesControllerProvider)
              .requireValue,
          [
            RegisteredDevice(deviceId: 'dev-1', name: 'Office'),
            RegisteredDevice(deviceId: 'dev-2', name: 'Second'),
          ],
        );
      },
    );

    test('rename returns deviceNotFound for unregistered deviceId', () async {
      final fakeRepo = _FakeRegisteredDevicesRepository(
        initial: [RegisteredDevice(deviceId: 'dev-1', name: 'First')],
      );
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      final result = await controller.rename('dev-999', 'Ghost');

      expect(result.isSuccess, isFalse);
      expect(result.error?.code, RegisteredDeviceErrorCode.deviceNotFound);
      expect(fakeRepo.saveCallCount, 0);
      expect(container.read(registeredDevicesControllerProvider).requireValue, [
        RegisteredDevice(deviceId: 'dev-1', name: 'First'),
      ]);
    });

    test('rename rejects empty deviceId or name without saving', () async {
      final fakeRepo = _FakeRegisteredDevicesRepository(
        initial: [RegisteredDevice(deviceId: 'dev-1', name: 'First')],
      );
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );

      final badId = await controller.rename('   ', 'New');
      expect(badId.error?.code, RegisteredDeviceErrorCode.invalidDeviceId);

      final badName = await controller.rename('dev-1', '   ');
      expect(badName.error?.code, RegisteredDeviceErrorCode.invalidName);

      expect(fakeRepo.saveCallCount, 0);
    });

    test('remove deletes existing device and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      await controller.register(deviceId: 'dev-1', name: 'First');
      await controller.register(deviceId: 'dev-2', name: 'Second');

      final result = await controller.remove('  DEV-1  ');
      expect(result, const RegisteredDeviceUpdateResult.success());
      expect(container.read(registeredDevicesControllerProvider).requireValue, [
        RegisteredDevice(deviceId: 'dev-2', name: 'Second'),
      ]);

      final reloadedContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(reloadedContainer.dispose);
      expect(
        reloadedContainer
            .read(registeredDevicesControllerProvider)
            .requireValue,
        [RegisteredDevice(deviceId: 'dev-2', name: 'Second')],
      );
    });

    test('remove is idempotent noOp for unregistered deviceId', () async {
      final fakeRepo = _FakeRegisteredDevicesRepository(
        initial: [RegisteredDevice(deviceId: 'dev-1', name: 'First')],
      );
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      final result = await controller.remove('dev-unknown');

      expect(result, const RegisteredDeviceUpdateResult.success());
      expect(fakeRepo.saveCallCount, 0);
      expect(container.read(registeredDevicesControllerProvider).requireValue, [
        RegisteredDevice(deviceId: 'dev-1', name: 'First'),
      ]);
    });

    test('remove rejects empty deviceId', () async {
      final fakeRepo = _FakeRegisteredDevicesRepository();
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      final result = await controller.remove('   ');

      expect(result.isSuccess, isFalse);
      expect(result.error?.code, RegisteredDeviceErrorCode.invalidDeviceId);
      expect(fakeRepo.saveCallCount, 0);
    });

    test('keeps previous state when repository save fails', () async {
      final initial = [RegisteredDevice(deviceId: 'dev-1', name: 'Initial')];
      final fakeRepo = _FakeRegisteredDevicesRepository(
        initial: initial,
        onSave: (_) async {
          throw const RegisteredDeviceException(
            code: RegisteredDeviceErrorCode.persistenceFailed,
            message: 'disk full',
          );
        },
      );
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );

      final registerResult = await controller.register(
        deviceId: 'dev-2',
        name: 'Second',
      );
      expect(registerResult.isSuccess, isFalse);
      expect(
        registerResult.error?.code,
        RegisteredDeviceErrorCode.persistenceFailed,
      );
      expect(
        container.read(registeredDevicesControllerProvider).requireValue,
        initial,
      );

      final renameResult = await controller.rename('dev-1', 'Updated');
      expect(renameResult.isSuccess, isFalse);
      expect(
        container.read(registeredDevicesControllerProvider).requireValue,
        initial,
      );

      final removeResult = await controller.remove('dev-1');
      expect(removeResult.isSuccess, isFalse);
      expect(
        container.read(registeredDevicesControllerProvider).requireValue,
        initial,
      );
    });

    test('serializes concurrent updates in call order', () async {
      final firstSaveCompleter = Completer<void>();
      var saveCount = 0;
      final fakeRepo = _FakeRegisteredDevicesRepository(
        onSave: (_) async {
          saveCount++;
          if (saveCount == 1) {
            await firstSaveCompleter.future;
          }
        },
      );
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );

      final registerFuture = controller.register(
        deviceId: 'dev-1',
        name: 'Initial',
      );
      final renameFuture = controller.rename('dev-1', 'Renamed');

      firstSaveCompleter.complete();
      final results = await Future.wait([registerFuture, renameFuture]);

      expect(results, [
        const RegisteredDeviceUpdateResult.success(),
        const RegisteredDeviceUpdateResult.success(),
      ]);
      expect(container.read(registeredDevicesControllerProvider).requireValue, [
        RegisteredDevice(deviceId: 'dev-1', name: 'Renamed'),
      ]);
    });

    test('returns failure when container is disposed during save', () async {
      final saveCompleter = Completer<void>();
      final fakeRepo = _FakeRegisteredDevicesRepository(
        onSave: (_) => saveCompleter.future,
      );
      final container = ProviderContainer(
        overrides: [
          registeredDevicesRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );

      final controller = container.read(
        registeredDevicesControllerProvider.notifier,
      );
      final future = controller.register(deviceId: 'dev-1', name: 'Desk');

      container.dispose();
      saveCompleter.complete();

      final result = await future;
      expect(result.isSuccess, isFalse);
      expect(result.error?.code, RegisteredDeviceErrorCode.unknown);
    });
  });
}
