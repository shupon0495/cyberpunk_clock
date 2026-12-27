import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:flutter/foundation.dart';

@immutable
class BleException implements Exception {
  const new({required this.code, this.message = ''});

  final BleErrorCode code;
  final String message;

  String get displayMessage => message.isNotEmpty ? message : code.name;

  @override
  String toString() => message.isNotEmpty
      ? 'BleException(${code.name}): $message'
      : 'BleException(${code.name})';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleException &&
        other.code == code &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(code, message);
}
