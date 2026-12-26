import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:flutter/foundation.dart';

@immutable
class BleScanState {
  const new({
    this.devices = const [],
    this.isScanning = false,
    this.hasScanned = false,
    this.errorMessage,
  });

  final List<BleScannedDevice> devices;
  final bool isScanning;
  final bool hasScanned;
  final String? errorMessage;

  BleScanState copyWith({
    List<BleScannedDevice>? devices,
    bool? isScanning,
    bool? hasScanned,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BleScanState(
      devices: devices ?? this.devices,
      isScanning: isScanning ?? this.isScanning,
      hasScanned: hasScanned ?? this.hasScanned,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleScanState &&
        listEquals(other.devices, devices) &&
        other.isScanning == isScanning &&
        other.hasScanned == hasScanned &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(devices),
    isScanning,
    hasScanned,
    errorMessage,
  );
}
