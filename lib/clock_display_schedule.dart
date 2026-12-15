import 'package:material_ui/material_ui.dart';

enum ClockDisplayType {
  time('時刻', Icons.schedule),
  temperature('気温', Icons.thermostat);

  const ClockDisplayType(this.label, this.icon);

  final String label;
  final IconData icon;
}

enum DeviceConnectionStatus {
  notConnected('未接続', Icons.bluetooth_disabled),
  paired('ペアリング済み', Icons.bluetooth_connected),
  connecting('接続中', Icons.bluetooth_searching);

  const DeviceConnectionStatus(this.label, this.icon);

  final String label;
  final IconData icon;

  Color colorFor(ColorScheme colorScheme) => switch (this) {
    notConnected => colorScheme.onSurfaceVariant,
    paired => colorScheme.primary,
    connecting => Color.lerp(
      colorScheme.brightness == Brightness.dark
          ? const Color(0xff81c784)
          : const Color(0xff2e7d32),
      colorScheme.primary,
      0.22,
    )!,
  };
}

const placeholderDeviceTime = '12:34';
const placeholderBatteryPercent = 82;
const placeholderTemperatureCelsius = 23.5;
const placeholderConnectionStatus = DeviceConnectionStatus.notConnected;
const defaultDisplaySeconds = 5;

/// Mutable BLE payload rows formatted as `[display item name, seconds]`.
final List<List<Object>> clockDisplaySchedule = <List<Object>>[
  <Object>[ClockDisplayType.time.label, defaultDisplaySeconds],
];
