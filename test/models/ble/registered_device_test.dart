import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RegisteredDevice', () {
    test('normalizes deviceId and trims name', () {
      final device = RegisteredDevice(
        deviceId: '  AA:BB:CC:11:22:33  ',
        name: '  Desk Clock  ',
      );

      expect(device.deviceId, 'aa:bb:cc:11:22:33');
      expect(device.name, 'Desk Clock');
    });

    test('throws invalidDeviceId when deviceId is empty or whitespace', () {
      for (final invalid in ['', '   ', '\t\n']) {
        expect(
          () => RegisteredDevice(deviceId: invalid, name: 'Clock'),
          throwsA(
            isA<RegisteredDeviceException>().having(
              (e) => e.code,
              'code',
              RegisteredDeviceErrorCode.invalidDeviceId,
            ),
          ),
        );
      }
    });

    test('throws invalidName when name is empty or whitespace', () {
      for (final invalid in ['', '   ', '\t\n']) {
        expect(
          () => RegisteredDevice(deviceId: 'dev-1', name: invalid),
          throwsA(
            isA<RegisteredDeviceException>().having(
              (e) => e.code,
              'code',
              RegisteredDeviceErrorCode.invalidName,
            ),
          ),
        );
      }
    });

    test('copyWith normalizes and validates updated fields', () {
      final device = RegisteredDevice(deviceId: 'dev-1', name: 'Old');

      final updated = device.copyWith(
        deviceId: '  DEV-2 ',
        name: '  New Clock  ',
      );
      expect(updated.deviceId, 'dev-2');
      expect(updated.name, 'New Clock');

      expect(
        () => device.copyWith(name: '   '),
        throwsA(
          isA<RegisteredDeviceException>().having(
            (e) => e.code,
            'code',
            RegisteredDeviceErrorCode.invalidName,
          ),
        ),
      );
    });

    test('toJson and fromJson round-trip with normalization', () {
      final device = RegisteredDevice(deviceId: 'AA-BB', name: 'Bedroom');
      expect(device.toJson(), {'deviceId': 'aa-bb', 'name': 'Bedroom'});

      final restored = RegisteredDevice.fromJson(const {
        'deviceId': '  AA-BB ',
        'name': '  Bedroom  ',
      });
      expect(restored, device);
      expect(restored.hashCode, device.hashCode);
    });

    test('fromJson throws on missing or non-string fields', () {
      expect(
        () => RegisteredDevice.fromJson(const {'name': 'Clock'}),
        throwsA(
          isA<RegisteredDeviceException>().having(
            (e) => e.code,
            'code',
            RegisteredDeviceErrorCode.invalidDeviceId,
          ),
        ),
      );
      expect(
        () =>
            RegisteredDevice.fromJson(const {'deviceId': 'dev-1', 'name': 123}),
        throwsA(
          isA<RegisteredDeviceException>().having(
            (e) => e.code,
            'code',
            RegisteredDeviceErrorCode.invalidName,
          ),
        ),
      );
    });

    test('tryFromJson returns null for invalid inputs and restores valid', () {
      expect(RegisteredDevice.tryFromJson(null), isNull);
      expect(RegisteredDevice.tryFromJson('not-a-map'), isNull);
      expect(RegisteredDevice.tryFromJson({'deviceId': 'dev-1'}), isNull);
      expect(
        RegisteredDevice.tryFromJson({'deviceId': 1, 'name': 'Clock'}),
        isNull,
      );
      expect(
        RegisteredDevice.tryFromJson({'deviceId': '   ', 'name': 'Clock'}),
        isNull,
      );
      expect(
        RegisteredDevice.tryFromJson({'deviceId': 'dev-1', 'name': '   '}),
        isNull,
      );

      expect(
        RegisteredDevice.tryFromJson({
          'deviceId': '  DEV-1 ',
          'name': '  Living Room ',
        }),
        RegisteredDevice(deviceId: 'dev-1', name: 'Living Room'),
      );
    });

    test('exception and update result support equality and toString', () {
      const error1 = RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.deviceNotFound,
        message: 'missing',
      );
      const error2 = RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.deviceNotFound,
        message: 'missing',
      );
      const emptyMessageError = RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.unknown,
      );

      expect(error1, error2);
      expect(error1.hashCode, error2.hashCode);
      expect(error1.displayMessage, 'missing');
      expect(emptyMessageError.displayMessage, 'unknown');
      expect(error1.toString(), contains('deviceNotFound'));
      expect(
        emptyMessageError.toString(),
        'RegisteredDeviceException(unknown)',
      );

      const ok1 = RegisteredDeviceUpdateResult.success();
      const ok2 = RegisteredDeviceUpdateResult.success();
      const fail1 = RegisteredDeviceUpdateResult.failure(error1);
      const fail2 = RegisteredDeviceUpdateResult.failure(error2);

      expect(ok1, ok2);
      expect(ok1.hashCode, ok2.hashCode);
      expect(ok1.isSuccess, isTrue);
      expect(ok1.error, isNull);
      expect(ok1.toString(), 'RegisteredDeviceUpdateResult.success()');

      expect(fail1, fail2);
      expect(fail1.hashCode, fail2.hashCode);
      expect(fail1.isSuccess, isFalse);
      expect(fail1.error, error1);
      expect(fail1.toString(), contains('failure'));
    });
  });
}
