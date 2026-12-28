import 'dart:convert';

import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RegisteredDevicesRepository {
  const new(this._preferences);

  static const storageKey = 'ble.registered_devices';

  final SharedPreferences _preferences;

  List<RegisteredDevice> load() {
    final raw = _preferences.get(storageKey);
    if (raw is! String || raw.trim().isEmpty) {
      return const [];
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on Object {
      return const [];
    }

    if (decoded is! List) {
      return const [];
    }

    final devices = <RegisteredDevice>[];
    for (final entry in decoded) {
      final device = RegisteredDevice.tryFromJson(entry);
      if (device == null) {
        continue;
      }

      final existingIndex = devices.indexWhere(
        (existing) => existing.deviceId == device.deviceId,
      );
      if (existingIndex >= 0) {
        devices[existingIndex] = device;
      } else {
        devices.add(device);
      }
    }

    return List<RegisteredDevice>.unmodifiable(devices);
  }

  Future<void> save(List<RegisteredDevice> devices) async {
    final deduplicated = <RegisteredDevice>[];
    for (final device in devices) {
      final existingIndex = deduplicated.indexWhere(
        (existing) => existing.deviceId == device.deviceId,
      );
      if (existingIndex >= 0) {
        deduplicated[existingIndex] = device;
      } else {
        deduplicated.add(device);
      }
    }

    final encoded = jsonEncode([
      for (final device in deduplicated) device.toJson(),
    ]);

    try {
      final saved = await _preferences.setString(storageKey, encoded);
      if (!saved) {
        throw const RegisteredDeviceException(
          code: RegisteredDeviceErrorCode.persistenceFailed,
          message: 'Failed to save $storageKey.',
        );
      }
    } on RegisteredDeviceException {
      rethrow;
    } on Object catch (error) {
      throw RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.persistenceFailed,
        message: 'Failed to save $storageKey: $error',
      );
    }
  }
}
