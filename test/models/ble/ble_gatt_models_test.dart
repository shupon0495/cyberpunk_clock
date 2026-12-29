import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_timeouts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BleGattCharacteristic', () {
    test('normalizes uuid to trimmed lowercase', () {
      final characteristic = BleGattCharacteristic(
        uuid: '  00002A19-0000-1000-8000-00805F9B34FB  ',
        properties: const [
          BleCharacteristicProperty.read,
          BleCharacteristicProperty.notify,
        ],
      );

      expect(characteristic.uuid, '00002a19-0000-1000-8000-00805f9b34fb');
    });

    test('defensively copies and locks properties list', () {
      final source = [BleCharacteristicProperty.read];
      final characteristic = BleGattCharacteristic(
        uuid: '2a19',
        properties: source,
      );

      source.add(BleCharacteristicProperty.notify);

      expect(characteristic.properties, [BleCharacteristicProperty.read]);
      expect(
        () => characteristic.properties.add(BleCharacteristicProperty.write),
        throwsUnsupportedError,
      );
    });

    test('supports value equality, hashCode, and toString', () {
      final a = BleGattCharacteristic(
        uuid: '2A19',
        properties: const [
          BleCharacteristicProperty.read,
          BleCharacteristicProperty.notify,
        ],
      );
      final b = BleGattCharacteristic(
        uuid: '2a19',
        properties: const [
          BleCharacteristicProperty.read,
          BleCharacteristicProperty.notify,
        ],
      );
      final c = BleGattCharacteristic(
        uuid: '2a19',
        properties: const [BleCharacteristicProperty.read],
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(a.toString(), contains('2a19'));
      expect(a.toString(), contains('read'));
    });
  });

  group('BleGattService', () {
    test('normalizes uuid to trimmed lowercase', () {
      final service = BleGattService(
        uuid: ' 0000180F-0000-1000-8000-00805F9B34FB ',
      );

      expect(service.uuid, '0000180f-0000-1000-8000-00805f9b34fb');
    });

    test('defensively copies and locks characteristics list', () {
      final characteristic = BleGattCharacteristic(
        uuid: '2a19',
        properties: const [BleCharacteristicProperty.read],
      );
      final source = [characteristic];
      final service = BleGattService(uuid: '180f', characteristics: source);

      source.clear();

      expect(service.characteristics, [characteristic]);
      expect(
        () => service.characteristics.add(characteristic),
        throwsUnsupportedError,
      );
    });

    test('supports value equality, hashCode, and toString', () {
      final a = BleGattService(
        uuid: '180F',
        characteristics: [
          BleGattCharacteristic(
            uuid: '2A19',
            properties: const [BleCharacteristicProperty.read],
          ),
        ],
      );
      final b = BleGattService(
        uuid: '180f',
        characteristics: [
          BleGattCharacteristic(
            uuid: '2a19',
            properties: const [BleCharacteristicProperty.read],
          ),
        ],
      );
      final c = BleGattService(uuid: '180a');
      final d = BleGattService(
        uuid: '180f',
        characteristics: [
          BleGattCharacteristic(
            uuid: '2a19',
            properties: const [BleCharacteristicProperty.notify],
          ),
        ],
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(a, isNot(d));
      expect(a.toString(), contains('180f'));
      expect(a.toString(), contains('2a19'));
    });
  });

  group('BleTimeouts', () {
    test('provides GATT default timeouts and includes them in equality', () {
      const defaults = BleTimeouts();
      const same = BleTimeouts();
      const diffDiscover = BleTimeouts(discoverServices: Duration(seconds: 15));
      const diffGatt = BleTimeouts(gattOperation: Duration(seconds: 8));

      expect(defaults.discoverServices, const Duration(seconds: 10));
      expect(defaults.gattOperation, const Duration(seconds: 5));
      expect(defaults, same);
      expect(defaults.hashCode, same.hashCode);
      expect(defaults, isNot(diffDiscover));
      expect(defaults, isNot(diffGatt));
    });
  });
}
