import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:flutter/foundation.dart';

@immutable
class BleControllerState {
  const new({
    this.phase = BlePhase.idle,
    this.devices = const [],
    this.hasScanned = false,
    this.deviceId,
    this.error,
  });

  final BlePhase phase;
  final List<BleScannedDevice> devices;
  final bool hasScanned;
  final String? deviceId;
  final BleException? error;

  bool get isBusy =>
      phase == BlePhase.startingScan ||
      phase == BlePhase.stoppingScan ||
      phase == BlePhase.connecting ||
      phase == BlePhase.disconnecting;

  bool get isScanning => phase == BlePhase.scanning;

  bool get isConnected => phase == BlePhase.connected;

  bool get needsRecovery => phase == BlePhase.recoveryRequired;

  BleControllerState copyWith({
    BlePhase? phase,
    List<BleScannedDevice>? devices,
    bool? hasScanned,
    String? deviceId,
    bool clearDeviceId = false,
    BleException? error,
    bool clearError = false,
  }) {
    return BleControllerState(
      phase: phase ?? this.phase,
      devices: devices ?? this.devices,
      hasScanned: hasScanned ?? this.hasScanned,
      deviceId: clearDeviceId ? null : (deviceId ?? this.deviceId),
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleControllerState &&
        other.phase == phase &&
        listEquals(other.devices, devices) &&
        other.hasScanned == hasScanned &&
        other.deviceId == deviceId &&
        other.error == error;
  }

  @override
  int get hashCode => Object.hash(
    phase,
    Object.hashAll(devices),
    hasScanned,
    deviceId,
    error,
  );
}
