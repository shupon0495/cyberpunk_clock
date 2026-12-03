import 'package:cyberpunk_clock/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Navigation bar switches between all four tabs', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final navigationBar = find.byType(NavigationBar);
    final scaffold = find.byType(Scaffold);

    expect(tester.widget<NavigationBar>(navigationBar).selectedIndex, 0);

    const labels = ['Clock', 'Alarm', 'Timer', 'Settings'];
    for (final index in [1, 2, 3, 0]) {
      final label = labels[index];
      await tester.tap(find.widgetWithText(NavigationDestination, label));
      await tester.pumpAndSettle();

      expect(tester.widget<NavigationBar>(navigationBar).selectedIndex, index);
      final body = tester.widget<Scaffold>(scaffold).body!;
      expect(
        find.descendant(of: find.byWidget(body), matching: find.text(label)),
        findsOneWidget,
      );
    }
  });

  testWidgets('BLE demo reports denied scan permission', (tester) async {
    const channel = MethodChannel('cyberpunk_clock/ble_permissions');
    final setHandler =
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler;
    setHandler(channel, (call) async {
      expect(call.method, 'requestScanPermissions');
      return false;
    });
    addTearDown(() => setHandler(channel, null));

    await tester.pumpWidget(const MyApp());
    await tester.tap(find.widgetWithText(NavigationDestination, 'Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan for BLE devices'));
    await tester.pumpAndSettle();

    expect(
      find.text('Allow Bluetooth scanning in Android app settings.'),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
  testWidgets('Appearance updates across tabs and survives an app restart', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'appearance': 'system,#312A79,system',
    });
    final preferences = await SharedPreferences.getInstance();

    Future<void> openSettings() async {
      await tester.tap(find.widgetWithText(NavigationDestination, 'Settings'));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(MyApp(preferences: preferences));
    await tester.pumpAndSettle();
    await openSettings();

    await tester.tap(find.byType(DropdownButtonFormField<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();

    expect(find.text('Custom color'), findsOneWidget);
    final cyanChoice = find.widgetWithText(ChoiceChip, 'Cyan');
    final customChoice = find.widgetWithText(ChoiceChip, 'Custom color');

    await tester.tap(find.text('Accent color'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    expect(tester.widget<ChoiceChip>(customChoice).selected, isTrue);
    await tester.tap(cyanChoice);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(cyanChoice).selected, isTrue);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Custom color'), findsOneWidget);
    expect(preferences.getString('appearance'), 'dark,#312A79,system');

    await tester.tap(find.text('Accent color'));
    await tester.pumpAndSettle();
    await tester.tap(cyanChoice);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Cyan'), findsOneWidget);

    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Space Mono').last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Alarm'));
    await tester.pumpAndSettle();

    void expectAppearanceOnCurrentTab() {
      final theme = Theme.of(tester.element(find.byType(Scaffold)));
      expect(theme.brightness, Brightness.dark);
      expect(
        theme.colorScheme,
        ColorScheme.fromSeed(
          seedColor: const Color(0xff00bcd4),
          brightness: Brightness.dark,
        ),
      );
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Space Mono');
    }

    expectAppearanceOnCurrentTab();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await preferences.reload();

    await tester.pumpWidget(MyApp(preferences: preferences));
    await tester.pumpAndSettle();
    expectAppearanceOnCurrentTab();
    await openSettings();
    expect(find.text('Cyan'), findsOneWidget);
    await tester.tap(find.text('Accent color'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(cyanChoice).selected, isTrue);
    expect(find.text('Space Mono'), findsOneWidget);
  });

  testWidgets('System theme follows platform brightness', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final dispatcher = tester.platformDispatcher;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    for (final brightness in [Brightness.dark, Brightness.light]) {
      dispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      final theme = Theme.of(tester.element(find.byType(Scaffold)));
      expect(theme.brightness, brightness);
    }
  });
}
