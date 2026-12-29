import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/registry/registered_devices_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'connected_registered_device_provider.g.dart';

@riverpod
RegisteredDevice? connectedRegisteredDevice(Ref ref) {
  final bleState = ref.watch(bleControllerProvider);
  if (bleState.phase != BlePhase.connected) {
    return null;
  }

  final rawDeviceId = bleState.deviceId;
  if (rawDeviceId == null) {
    return null;
  }

  final normalizedId = RegisteredDevice.normalizeDeviceId(rawDeviceId);
  if (normalizedId.isEmpty) {
    return null;
  }

  final devices =
      ref.watch(registeredDevicesControllerProvider).asData?.value ?? const [];
  for (final device in devices) {
    if (device.deviceId == normalizedId) {
      return device;
    }
  }
  return null;
}
