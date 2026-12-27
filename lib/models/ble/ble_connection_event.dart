import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:flutter/foundation.dart';

@immutable
class BleConnectionEvent {
  const new({
    required this.deviceId,
    required this.isConnected,
    this.errorMessage,
    this.errorCode,
  });

  final String deviceId;
  final bool isConnected;
  final String? errorMessage;
  final BleErrorCode? errorCode;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleConnectionEvent &&
        other.deviceId == deviceId &&
        other.isConnected == isConnected &&
        other.errorMessage == errorMessage &&
        other.errorCode == errorCode;
  }

  @override
  int get hashCode =>
      Object.hash(deviceId, isConnected, errorMessage, errorCode);
}
