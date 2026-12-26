import 'package:flutter/foundation.dart';

enum BleConnectionStatus { disconnected, connecting, connected, disconnecting }

@immutable
class BleConnectionState {
  const new({
    this.status = BleConnectionStatus.disconnected,
    this.deviceId,
    this.errorMessage,
  });

  final BleConnectionStatus status;
  final String? deviceId;
  final String? errorMessage;

  bool get isConnected => status == BleConnectionStatus.connected;

  bool get isBusy =>
      status == BleConnectionStatus.connecting ||
      status == BleConnectionStatus.disconnecting;

  BleConnectionState copyWith({
    BleConnectionStatus? status,
    String? deviceId,
    bool clearDeviceId = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BleConnectionState(
      status: status ?? this.status,
      deviceId: clearDeviceId ? null : (deviceId ?? this.deviceId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleConnectionState &&
        other.status == status &&
        other.deviceId == deviceId &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(status, deviceId, errorMessage);
}
