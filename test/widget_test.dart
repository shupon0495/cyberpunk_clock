import 'package:cyberpunk_clock/app.dart';
import 'package:cyberpunk_clock/layouts/app_shell.dart';
import 'package:cyberpunk_clock/pages/devices/devices_page.dart';
import 'package:cyberpunk_clock/pages/home/home_page.dart';
import 'package:cyberpunk_clock/pages/settings/settings_page.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/di/shared_preferences_provider.dart';
import 'package:cyberpunk_clock/providers/theme/state/theme_provider.dart';
import 'package:cyberpunk_clock/repositories/theme/appearance_repository.dart';
import 'package:cyberpunk_clock/router/app_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_ble_service.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    Map<String, Object> initialValues = const {},
  }) async {
    final fakeBleService = FakeBleService();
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
  }

  testWidgets('KEIKO redirects to /device with saved theme on startup', (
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

  testWidgets('direct navigation displays each page with AppShell', (
    tester,
  ) async {
    await pumpApp(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    final router = container.read(appRouterProvider);

    final cases = [
      (path: '/home', page: HomePage),
      (path: '/settings', page: SettingsPage),
      (path: '/device', page: DevicesPage),
    ];

    for (final testCase in cases) {
      router.go(testCase.path);
      await tester.pumpAndSettle();

      expect(find.byType(testCase.page), findsOneWidget);
      expect(find.text('KEIKO'), findsOneWidget);
    }
  });

  testWidgets('device button in AppBar navigates to /device', (tester) async {
    await pumpApp(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    container.read(appRouterProvider).go('/home');
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);

    await tester.tap(find.byTooltip('Devices'));
    await tester.pumpAndSettle();
    expect(find.byType(DevicesPage), findsOneWidget);
  });
}
