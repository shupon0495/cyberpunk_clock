import 'dart:convert';

import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/repositories/ble/registered_devices_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingSharedPreferences implements SharedPreferences {
  new({
    Map<String, Object>? initialValues,
    this.setStringResult = true,
    this.throwOnSetString = false,
  }) : _storage = Map<String, Object>.of(initialValues ?? const {});

  final Map<String, Object> _storage;
  final bool setStringResult;
  final bool throwOnSetString;

  @override
  Object? get(String key) => _storage[key];

  @override
  Future<bool> setString(String key, String value) async {
    if (throwOnSetString) {
      throw StateError('storage error');
    }
    if (!setStringResult) {
      return false;
    }
    _storage[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('RegisteredDevicesRepository', () {
    test('load returns empty list when nothing is stored', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = RegisteredDevicesRepository(preferences);

      expect(repository.load(), isEmpty);
    });

    test('save and load persist and restore devices in order', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = RegisteredDevicesRepository(preferences);

      final devices = [
        RegisteredDevice(deviceId: 'AA:BB:01', name: 'Desk'),
        RegisteredDevice(deviceId: 'AA:BB:02', name: 'Bedside'),
      ];
      await repository.save(devices);

      final reloaded = RegisteredDevicesRepository(preferences).load();
      expect(reloaded, devices);
      expect(
        () => reloaded.add(RegisteredDevice(deviceId: 'dev-3', name: 'Extra')),
        throwsUnsupportedError,
      );
    });

    test(
      'load falls back to empty list for corrupted or non-list JSON',
      () async {
        for (final raw in <Object>[
          '',
          '   ',
          '{invalid json',
          '{}',
          '123',
          42,
          true,
        ]) {
          final preferences = _FailingSharedPreferences(
            initialValues: {RegisteredDevicesRepository.storageKey: raw},
          );
          final repository = RegisteredDevicesRepository(preferences);

          expect(repository.load(), isEmpty);
        }
      },
    );

    test(
      'load skips invalid entries and keeps valid entries with last-write-wins '
      'deduplication preserving first position',
      () async {
        final raw = jsonEncode([
          null,
          'invalid',
          {'deviceId': '  AA:01  ', 'name': 'Old Name'},
          {'deviceId': '', 'name': 'Empty Id'},
          {'deviceId': 'bb:02', 'name': '   '},
          {'deviceId': 123, 'name': 'NonStringId'},
          {'deviceId': 'cc:03', 'name': 'Kitchen'},
          {'deviceId': 'aa:01', 'name': 'Updated Name'},
        ]);
        SharedPreferences.setMockInitialValues({
          RegisteredDevicesRepository.storageKey: raw,
        });
        final preferences = await SharedPreferences.getInstance();
        final repository = RegisteredDevicesRepository(preferences);

        expect(repository.load(), [
          RegisteredDevice(deviceId: 'aa:01', name: 'Updated Name'),
          RegisteredDevice(deviceId: 'cc:03', name: 'Kitchen'),
        ]);
      },
    );

    test('save deduplicates duplicate deviceIds preserving order', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = RegisteredDevicesRepository(preferences);

      await repository.save([
        RegisteredDevice(deviceId: 'dev-1', name: 'First'),
        RegisteredDevice(deviceId: 'dev-2', name: 'Second'),
        RegisteredDevice(deviceId: 'DEV-1', name: 'First Updated'),
      ]);

      expect(repository.load(), [
        RegisteredDevice(deviceId: 'dev-1', name: 'First Updated'),
        RegisteredDevice(deviceId: 'dev-2', name: 'Second'),
      ]);
    });

    test(
      'save throws RegisteredDeviceException when setString returns false',
      () async {
        final preferences = _FailingSharedPreferences(setStringResult: false);
        final repository = RegisteredDevicesRepository(preferences);

        await expectLater(
          repository.save([RegisteredDevice(deviceId: 'dev-1', name: 'Desk')]),
          throwsA(
            isA<RegisteredDeviceException>().having(
              (e) => e.code,
              'code',
              RegisteredDeviceErrorCode.persistenceFailed,
            ),
          ),
        );
      },
    );

    test(
      'save throws RegisteredDeviceException when setString throws',
      () async {
        final preferences = _FailingSharedPreferences(throwOnSetString: true);
        final repository = RegisteredDevicesRepository(preferences);

        await expectLater(
          repository.save([RegisteredDevice(deviceId: 'dev-1', name: 'Desk')]),
          throwsA(
            isA<RegisteredDeviceException>().having(
              (e) => e.code,
              'code',
              RegisteredDeviceErrorCode.persistenceFailed,
            ),
          ),
        );
      },
    );
  });
}
