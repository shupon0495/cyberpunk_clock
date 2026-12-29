import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:flutter/foundation.dart';

@immutable
class BleGattCharacteristic {
  new({
    required String uuid,
    List<BleCharacteristicProperty> properties = const [],
  }) : uuid = uuid.trim().toLowerCase(),
       properties = List<BleCharacteristicProperty>.unmodifiable(properties);

  final String uuid;
  final List<BleCharacteristicProperty> properties;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleGattCharacteristic &&
        other.uuid == uuid &&
        listEquals(other.properties, properties);
  }

  @override
  int get hashCode => Object.hash(uuid, Object.hashAll(properties));

  @override
  String toString() =>
      'BleGattCharacteristic(uuid: $uuid, properties: $properties)';
}
