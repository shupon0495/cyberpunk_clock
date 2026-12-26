import 'package:flutter/foundation.dart';

@immutable
class BleScannedDevice {
  const new({
    required this.deviceId,
    this.name,
    this.rssi,
    this.services = const [],
  });

  final String deviceId;
  final String? name;
  final int? rssi;
  final List<String> services;

  String get displayName {
    final trimmed = name?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return trimmed;
    }
    return deviceId;
  }

  BleScannedDevice copyWith({
    String? deviceId,
    String? name,
    int? rssi,
    List<String>? services,
  }) {
    return BleScannedDevice(
      deviceId: deviceId ?? this.deviceId,
      name: name ?? this.name,
      rssi: rssi ?? this.rssi,
      services: services ?? this.services,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleScannedDevice &&
        other.deviceId == deviceId &&
        other.name == name &&
        other.rssi == rssi &&
        listEquals(other.services, services);
  }

  @override
  int get hashCode =>
      Object.hash(deviceId, name, rssi, Object.hashAll(services));
}
