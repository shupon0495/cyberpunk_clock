import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:flutter/foundation.dart';

@immutable
class BleGattService {
  new({
    required String uuid,
    List<BleGattCharacteristic> characteristics = const [],
  }) : uuid = uuid.trim().toLowerCase(),
       characteristics = List<BleGattCharacteristic>.unmodifiable(
         characteristics,
       );

  final String uuid;
  final List<BleGattCharacteristic> characteristics;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleGattService &&
        other.uuid == uuid &&
        listEquals(other.characteristics, characteristics);
  }

  @override
  int get hashCode => Object.hash(uuid, Object.hashAll(characteristics));

  @override
  String toString() =>
      'BleGattService(uuid: $uuid, characteristics: $characteristics)';
}
