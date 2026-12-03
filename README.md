# cyberpunk_clock

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Bluetooth connection

On Android, iOS, Linux, or Windows, open **Settings → Bluetooth connection**.
Select **Scan for BLE devices**, then select your clock. The app checks for the
clock's GATT service before saving the registration.

On **Home**, use **Connect** to connect to the registered clock, **Send PING**
to check the GATT write, and **Disconnect** to end the connection. The app
remembers the registered clock after restart.

See the [BLE connection report](docs/reports/2026-12-03-bluetooth-settings.md)
for the service and characteristic UUIDs.
