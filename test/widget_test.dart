import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cyberpunk_clock/app.dart';
import 'package:cyberpunk_clock/layouts/app_shell.dart';
import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/models/ble/ble_standard_uuids.dart';
import 'package:cyberpunk_clock/pages/devices/device_scan_page.dart';
import 'package:cyberpunk_clock/pages/devices/devices_page.dart';
import 'package:cyberpunk_clock/pages/home/home_page.dart';
import 'package:cyberpunk_clock/pages/settings/settings_page.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/di/shared_preferences_provider.dart';
import 'package:cyberpunk_clock/providers/theme/state/theme_provider.dart';
import 'package:cyberpunk_clock/repositories/ble/registered_devices_repository.dart';
import 'package:cyberpunk_clock/repositories/theme/appearance_repository.dart';
import 'package:cyberpunk_clock/router/app_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_ble_service.dart';

void main() {
  Future<FakeBleService> pumpApp(
    WidgetTester tester, {
    Map<String, Object> initialValues = const {},
    BleAvailabilityState initialAvailability = BleAvailabilityState.poweredOn,
  }) async {
    final fakeBleService = FakeBleService(
      initialAvailability: initialAvailability,
    );
    addTearDown(fakeBleService.dispose);

    SharedPreferences.setMockInitialValues(initialValues);
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bleServiceProvider.overrideWithValue(fakeBleService),
          sharedPreferencesProvider.overrideWithValue(preferences),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    return fakeBleService;
  }

  testWidgets('KEIKO redirects to /devices with saved theme on startup', (
    tester,
  ) async {
    await pumpApp(
      tester,
      initialValues: {
        AppearanceRepository.modeKey: 'dark',
        AppearanceRepository.colorKey: '#123456',
        AppearanceRepository.fontKey: 'orbitron',
      },
    );

    final title = find.text('KEIKO');
    expect(title, findsOneWidget);
    expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
    expect(find.byType(DevicesPage), findsOneWidget);
    expect(find.text('登録済みの機器がありません'), findsOneWidget);
  });

  testWidgets(
    'updating ThemeController dynamically updates MaterialApp theme',
    (tester) async {
      await pumpApp(
        tester,
        initialValues: {AppearanceRepository.modeKey: 'light'},
      );

      final title = find.text('KEIKO');
      expect(Theme.of(tester.element(title)).brightness, Brightness.light);

      final container = ProviderScope.containerOf(tester.element(title));
      final result = await container
          .read(themeControllerProvider.notifier)
          .setMode(ThemeMode.dark);
      expect(result.isSuccess, isTrue);
      await tester.pumpAndSettle();

      expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
      expect(
        container.read(themeControllerProvider).asData?.value.mode,
        ThemeMode.dark,
      );
    },
  );

  testWidgets(
    'App falls back to default theme when sharedPreferencesProvider is missing',
    (tester) async {
      final fakeBleService = FakeBleService();
      addTearDown(fakeBleService.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [bleServiceProvider.overrideWithValue(fakeBleService)],
          child: const App(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('KEIKO'), findsOneWidget);
      expect(find.byType(DevicesPage), findsOneWidget);
    },
  );

  testWidgets('direct navigation displays each page with AppShell', (
    tester,
  ) async {
    await pumpApp(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    final router = container.read(appRouterProvider);

    final cases = [
      (path: '/home', page: HomePage, title: 'KEIKO'),
      (path: '/settings', page: SettingsPage, title: '設定'),
      (path: '/devices', page: DevicesPage, title: 'KEIKO'),
      (path: '/device', page: DevicesPage, title: 'KEIKO'),
    ];

    for (final testCase in cases) {
      router.go(testCase.path);
      await tester.pumpAndSettle();

      expect(find.byType(testCase.page), findsOneWidget);
      expect(find.text(testCase.title), findsOneWidget);
    }
  });

  testWidgets('settings button in AppBar navigates to /settings and back', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('設定'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('外観設定'), findsOneWidget);

    await tester.tap(find.byTooltip('戻る'));
    await tester.pumpAndSettle();
    expect(find.byType(DevicesPage), findsOneWidget);
  });

  testWidgets(
    'tapping registered device navigates immediately to /home and shows '
    'battery and device info',
    (tester) async {
      final fakeBleService = await pumpApp(
        tester,
        initialValues: {
          RegisteredDevicesRepository.storageKey: jsonEncode([
            {'deviceId': 'aa:bb:cc:dd:ee:01', 'name': 'Desk Clock'},
          ]),
        },
      );

      fakeBleService
        ..discoveredServices = [
          BleGattService(
            uuid: BleStandardUuids.batteryService,
            characteristics: [
              BleGattCharacteristic(
                uuid: BleStandardUuids.batteryLevel,
                properties: const [BleCharacteristicProperty.read],
              ),
            ],
          ),
          BleGattService(
            uuid: BleStandardUuids.deviceInformationService,
            characteristics: [
              BleGattCharacteristic(
                uuid: BleStandardUuids.manufacturerName,
                properties: const [BleCharacteristicProperty.read],
              ),
              BleGattCharacteristic(
                uuid: BleStandardUuids.modelNumber,
                properties: const [BleCharacteristicProperty.read],
              ),
            ],
          ),
        ]
        ..readCharacteristicResults[BleStandardUuids.batteryLevel] =
            Uint8List.fromList([85])
        ..readCharacteristicResults[BleStandardUuids.manufacturerName] =
            Uint8List.fromList(utf8.encode('KEIKO Labs'))
        ..readCharacteristicResults[BleStandardUuids.modelNumber] =
            Uint8List.fromList(utf8.encode('K-01'));

      expect(find.text('Desk Clock'), findsOneWidget);

      await tester.tap(find.text('Desk Clock'));
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);
      expect(find.text('Desk Clock'), findsOneWidget);
      expect(find.text('85%'), findsOneWidget);
      expect(find.text('KEIKO Labs'), findsOneWidget);
      expect(find.text('K-01'), findsOneWidget);
    },
  );

  testWidgets('scan page registers selected device and navigates to /home', (
    tester,
  ) async {
    final fakeBleService = await pumpApp(tester);

    await tester.tap(find.text('機器を追加'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(DeviceScanPage), findsOneWidget);

    fakeBleService.emitScanDevice(
      const BleScannedDevice(
        deviceId: '11:22:33:44:55:66',
        name: 'KEIKO Clock',
        rssi: -55,
      ),
    );
    await tester.pump();

    expect(find.text('KEIKO Clock'), findsOneWidget);
    await tester.tap(find.text('KEIKO Clock'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('機器を登録'), findsOneWidget);
    await tester.tap(find.text('登録して接続'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('KEIKO Clock'), findsOneWidget);
  });

  testWidgets('Bluetooth off shows availability banner', (tester) async {
    await pumpApp(tester, initialAvailability: BleAvailabilityState.poweredOff);

    expect(
      find.text('Bluetooth がオフになっています。機器と通信するには有効にしてください。'),
      findsOneWidget,
    );
  });

  testWidgets(
    'scan page stops scan once pending startup completes after dispose',
    (tester) async {
      final fakeBleService = await pumpApp(tester);
      final startScanCompleter = Completer<void>();
      fakeBleService.startScanCompleter = startScanCompleter;

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );

      await tester.tap(find.text('機器を追加'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(DeviceScanPage), findsOneWidget);
      expect(
        container.read(bleControllerProvider).phase,
        BlePhase.startingScan,
      );

      // Leave scan page while scan startup is still pending.
      await tester.tap(find.byTooltip('戻る'));
      await tester.pumpAndSettle();
      expect(find.byType(DevicesPage), findsOneWidget);
      expect(fakeBleService.stopScanCallCount, 0);

      // Complete startup; scan page should stop the scan that just started.
      startScanCompleter.complete();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakeBleService.stopScanCallCount, 1);
      expect(container.read(bleControllerProvider).phase, BlePhase.idle);
    },
  );

  testWidgets(
    'scan page waits for stoppingScan before connecting after registration',
    (tester) async {
      final fakeBleService = await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );

      await tester.tap(find.text('機器を追加'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      fakeBleService.emitScanDevice(
        const BleScannedDevice(
          deviceId: 'aa:bb:cc:dd:ee:99',
          name: 'KEIKO Delayed',
          rssi: -60,
        ),
      );
      await tester.pump();

      await tester.tap(find.text('KEIKO Delayed'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('機器を登録'), findsOneWidget);

      // Enter stoppingScan while the registration dialog is open.
      final stopScanCompleter = Completer<void>();
      fakeBleService.stopScanCompleter = stopScanCompleter;
      unawaited(container.read(bleControllerProvider.notifier).stopScan());
      await tester.pump();
      expect(
        container.read(bleControllerProvider).phase,
        BlePhase.stoppingScan,
      );

      await tester.tap(find.text('登録して接続'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Still on scan page until stopScan finishes.
      expect(find.byType(DeviceScanPage), findsOneWidget);

      stopScanCompleter.complete();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(HomePage), findsOneWidget);
      expect(find.text('KEIKO Delayed'), findsOneWidget);
      expect(container.read(bleControllerProvider).phase, BlePhase.connected);
    },
  );

  testWidgets(
    'scan page reports rejection and stays on page when connection is blocked',
    (tester) async {
      final fakeBleService = await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );

      await tester.tap(find.text('機器を追加'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      fakeBleService.emitScanDevice(
        const BleScannedDevice(
          deviceId: 'aa:bb:cc:dd:ee:88',
          name: 'KEIKO Blocked',
          rssi: -65,
        ),
      );
      await tester.pump();

      await tester.tap(find.text('KEIKO Blocked'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Turn Bluetooth off while dialog is open.
      fakeBleService.emitAvailability(BleAvailabilityState.poweredOff);
      await tester.pump();

      await tester.tap(find.text('登録して接続'));
      await tester.pumpAndSettle();

      expect(find.byType(DeviceScanPage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
      expect(find.textContaining('機器を登録しました。'), findsOneWidget);
      expect(container.read(bleControllerProvider).phase, BlePhase.idle);
    },
  );

  testWidgets('removing connected device aborts when disconnection fails', (
    tester,
  ) async {
    final fakeBleService = await pumpApp(
      tester,
      initialValues: {
        RegisteredDevicesRepository.storageKey: jsonEncode([
          {'deviceId': 'aa:bb:cc:dd:ee:01', 'name': 'Desk Clock'},
        ]),
      },
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    await container
        .read(bleControllerProvider.notifier)
        .connect('aa:bb:cc:dd:ee:01');
    await tester.pumpAndSettle();
    expect(container.read(bleControllerProvider).phase, BlePhase.connected);

    fakeBleService.disconnectLeavesConnected = true;

    await tester.tap(find.byTooltip('メニュー'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登録を解除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.text('Desk Clock'), findsOneWidget);
    expect(container.read(bleControllerProvider).phase, BlePhase.connected);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets(
    'home page displays disconnection error while remaining connected',
    (tester) async {
      final fakeBleService = await pumpApp(
        tester,
        initialValues: {
          RegisteredDevicesRepository.storageKey: jsonEncode([
            {'deviceId': 'aa:bb:cc:dd:ee:01', 'name': 'Desk Clock'},
          ]),
        },
      );

      await tester.tap(find.text('Desk Clock'));
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);

      fakeBleService.disconnectLeavesConnected = true;

      await tester.tap(find.text('切断'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.text('接続中'), findsOneWidget);
      expect(find.text('BLE 通信で予期しないエラーが発生しました。'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets('availability error shows retry banner and recovers on tap', (
    tester,
  ) async {
    final fakeBleService = FakeBleService()
      ..getAvailabilityStateError = const BleException(
        code: BleErrorCode.operationTimeout,
        message: 'timeout',
      );
    addTearDown(fakeBleService.dispose);

    SharedPreferences.setMockInitialValues(const {});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bleServiceProvider.overrideWithValue(fakeBleService),
          sharedPreferencesProvider.overrideWithValue(preferences),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('再確認'), findsOneWidget);

    fakeBleService.getAvailabilityStateError = null;
    await tester.tap(find.text('再確認'));
    await tester.pumpAndSettle();

    expect(find.text('再確認'), findsNothing);
  });

  testWidgets(
    'home page reports rejection when reconnecting while another device '
    'is connected',
    (tester) async {
      await pumpApp(
        tester,
        initialValues: {
          RegisteredDevicesRepository.storageKey: jsonEncode([
            {'deviceId': 'aa:bb:cc:dd:ee:01', 'name': 'Clock A'},
            {'deviceId': 'aa:bb:cc:dd:ee:02', 'name': 'Clock B'},
          ]),
        },
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(bleControllerProvider.notifier)
          .connect('aa:bb:cc:dd:ee:02');
      container
          .read(appRouterProvider)
          .go('/home?deviceId=aa%3Abb%3Acc%3Add%3Aee%3A01');
      await tester.pumpAndSettle();

      await tester.tap(find.text('再接続'));
      await tester.pumpAndSettle();

      expect(find.text('別の機器に接続中です。先に切断してから切り替えてください。'), findsOneWidget);
    },
  );
}
