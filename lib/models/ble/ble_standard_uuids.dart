abstract final class BleStandardUuids {
  static const String bluetoothBaseUuidSuffix = '-0000-1000-8000-00805f9b34fb';

  // Battery Service (BAS)
  static const String batteryService = '180f';
  static const String batteryLevel = '2a19';

  // Device Information Service (DIS)
  static const String deviceInformationService = '180a';
  static const String manufacturerName = '2a29';
  static const String modelNumber = '2a24';
  static const String serialNumber = '2a25';
  static const String hardwareRevision = '2a27';
  static const String firmwareRevision = '2a26';
  static const String softwareRevision = '2a28';

  static final RegExp _short16BitPattern = RegExp(r'^[0-9a-f]{4}$');
  static final RegExp _short32BitPattern = RegExp(r'^[0-9a-f]{8}$');

  /// Normalizes a BLE UUID string to lowercase, expanding 16-bit and 32-bit
  /// Bluetooth SIG short UUIDs to their full 128-bit representation.
  static String normalizeUuid(String uuid) {
    final normalized = uuid.trim().toLowerCase();
    if (_short16BitPattern.hasMatch(normalized)) {
      return '0000$normalized$bluetoothBaseUuidSuffix';
    }
    if (_short32BitPattern.hasMatch(normalized)) {
      return '$normalized$bluetoothBaseUuidSuffix';
    }
    return normalized;
  }

  /// Returns whether two BLE UUIDs represent the same identifier, absorbing
  /// 16-bit/32-bit short vs 128-bit full UUID differences and casing.
  static bool isSameUuid(String a, String b) {
    final normalizedA = normalizeUuid(a);
    if (normalizedA.isEmpty) return false;
    return normalizedA == normalizeUuid(b);
  }
}
