import 'package:cyberpunk_clock/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_ble/universal_ble.dart';

void main() {
  testWidgets(
    'Settings registers a clock and Home reconnects after an app restart',
    (tester) async {
      final peripheral = _DemoPeripheral();
      UniversalBle.clearQueue();
      UniversalBle.setInstance(peripheral);
      const permissions = MethodChannel('cyberpunk_clock/ble_permissions');
      final messenger = tester.binding.defaultBinaryMessenger;
      var permissionGranted = false;
      messenger.setMockMethodCallHandler(permissions, (call) async {
        expect(call.method, 'requestScanPermissions');
        return permissionGranted;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));

      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      await tester.pumpWidget(MyApp(preferences: preferences));
      await tester.tap(find.widgetWithText(NavigationDestination, 'Settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bluetooth connection'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );

      if (defaultTargetPlatform == TargetPlatform.android) {
        await tester.tap(find.text('Scan for BLE devices'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Allow Bluetooth access in Android app settings.',
          ),
          findsOneWidget,
        );
        expect(peripheral.scanning, isFalse);
        permissionGranted = true;
      }

      await tester.tap(find.text('Scan for BLE devices'));
      await tester.pumpAndSettle();
      expect(peripheral.scanning, isTrue);

      peripheral.updateScanResult(
        BleDevice(deviceId: _DemoPeripheral.id, name: 'Android Demo'),
      );
      await tester.pumpAndSettle();
      peripheral.exposesClockService = false;
      await tester.tap(find.text('Android Demo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Clock service unavailable.'), findsOneWidget);
      expect(preferences.getStringList('registered_clock'), isNull);
      expect(peripheral.connectedDevice, isNull);

      peripheral.exposesClockService = true;
      await tester.tap(find.text('Android Demo'));
      await tester.pumpAndSettle();

      expect(peripheral.scanning, isFalse);
      expect(peripheral.connectedDevice, isNull);
      expect(find.text('Clock registered. Connect from Home.'), findsOneWidget);
      await tester.tap(find.text('Go to Home'));
      await tester.pumpAndSettle();
      expect(find.text('Android Demo'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await preferences.reload();
      await tester.pumpWidget(MyApp(preferences: preferences));
      await tester.pumpAndSettle();
      expect(find.text('Android Demo'), findsOneWidget);

      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(peripheral.connectedDevice, _DemoPeripheral.id);
      expect(find.text('Connected. Ready to send PING.'), findsOneWidget);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Deco'));
      await tester.pumpAndSettle();
      expect(peripheral.connectedDevice, _DemoPeripheral.id);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Send PING'));
      await tester.pumpAndSettle();
      expect(peripheral.received, [0x50, 0x49, 0x4e, 0x47]);
      expect(find.text('PING sent. GATT write acknowledged.'), findsOneWidget);

      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      expect(peripheral.connectedDevice, isNull);
      expect(find.text('Disconnected.'), findsOneWidget);

      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      await peripheral.disconnect(_DemoPeripheral.id);
      await tester.pumpAndSettle();
      expect(find.text('Connect'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.linux,
      TargetPlatform.windows,
    }),
  );
}

class _DemoPeripheral extends UniversalBlePlatform {
  static const id = 'aa:bb:cc:dd:ee:ff';
  static const _service = '259d5ef0-65d6-40b3-8973-6706abb961de';
  static const _characteristic = '259d5ef1-65d6-40b3-8973-6706abb961de';

  bool scanning = false;
  bool exposesClockService = true;
  String? connectedDevice;
  Uint8List? received;

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async =>
      AvailabilityState.poweredOn;

  @override
  Future<void> startScan({
    ScanFilter? scanFilter,
    PlatformConfig? platformConfig,
  }) async {
    scanning = true;
  }

  @override
  Future<void> stopScan() async {
    scanning = false;
  }

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async {
    expect(scanning, isFalse);
    connectedDevice = deviceId;
    updateConnection(deviceId, true);
  }

  @override
  Future<List<BleService>> discoverServices(
    String deviceId,
    bool withDescriptors, {
    DiscoverServicesPlatformConfig? platformConfig,
  }) async => [
    if (exposesClockService)
      BleService(_service, [
        BleCharacteristic(_characteristic, [CharacteristicProperty.write], []),
      ]),
  ];

  @override
  Future<void> writeValue(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
    BleOutputProperty bleOutputProperty,
  ) async {
    expect(deviceId, connectedDevice);
    expect(service, _service);
    expect(characteristic, _characteristic);
    expect(bleOutputProperty, BleOutputProperty.withResponse);
    received = value;
  }

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async =>
      connectedDevice == deviceId
      ? BleConnectionState.connected
      : BleConnectionState.disconnected;

  @override
  Future<void> disconnect(String deviceId) async {
    connectedDevice = null;
    updateConnection(deviceId, false);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
