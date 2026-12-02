import 'package:cyberpunk_clock/main.dart';
// Keep compatibility with the project's minimum Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });
}
