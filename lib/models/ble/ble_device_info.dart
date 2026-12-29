import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Decodes a Bluetooth SIG Battery Level characteristic payload.
///
/// The first byte represents the battery percentage in the range `0..100`.
/// Returns `null` when [bytes] is empty or the value exceeds `100`.
int? decodeBleBatteryLevel(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final level = bytes.first;
  if (level > 100) return null;
  return level;
}

/// Decodes a UTF-8 characteristic string payload, stripping trailing NUL
/// terminators (`\x00`) and surrounding whitespace.
///
/// Returns `null` if the resulting string is empty.
String? decodeBleUtf8String(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final decoded = utf8.decode(bytes, allowMalformed: true);
  final cleaned = decoded.replaceFirst(RegExp(r'[\x00\s]+$'), '').trim();
  return cleaned.isEmpty ? null : cleaned;
}

@immutable
class BleDeviceInfo {
  const new({
    this.manufacturerName,
    this.modelNumber,
    this.serialNumber,
    this.hardwareRevision,
    this.firmwareRevision,
    this.softwareRevision,
  });

  final String? manufacturerName;
  final String? modelNumber;
  final String? serialNumber;
  final String? hardwareRevision;
  final String? firmwareRevision;
  final String? softwareRevision;

  bool get isEmpty =>
      manufacturerName == null &&
      modelNumber == null &&
      serialNumber == null &&
      hardwareRevision == null &&
      firmwareRevision == null &&
      softwareRevision == null;

  bool get isNotEmpty => !isEmpty;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleDeviceInfo &&
        other.manufacturerName == manufacturerName &&
        other.modelNumber == modelNumber &&
        other.serialNumber == serialNumber &&
        other.hardwareRevision == hardwareRevision &&
        other.firmwareRevision == firmwareRevision &&
        other.softwareRevision == softwareRevision;
  }

  @override
  int get hashCode => Object.hash(
    manufacturerName,
    modelNumber,
    serialNumber,
    hardwareRevision,
    firmwareRevision,
    softwareRevision,
  );

  @override
  String toString() =>
      'BleDeviceInfo('
      'manufacturerName: $manufacturerName, '
      'modelNumber: $modelNumber, '
      'serialNumber: $serialNumber, '
      'hardwareRevision: $hardwareRevision, '
      'firmwareRevision: $firmwareRevision, '
      'softwareRevision: $softwareRevision)';
}
