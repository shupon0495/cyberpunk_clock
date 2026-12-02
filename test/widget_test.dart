import 'package:cyberpunk_clock/main.dart';
// Keep compatibility with the project's minimum Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Navigation bar switches between all three tabs', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final navigationBar = find.byType(NavigationBar);
    final scaffold = find.byType(Scaffold);

    expect(tester.widget<NavigationBar>(navigationBar).selectedIndex, 0);

    const labels = ['Clock', 'Deco', 'Settings'];
    final destinations = tester.widgetList<NavigationDestination>(
      find.byType(NavigationDestination),
    );
    expect(destinations.map((destination) => destination.label), labels);

    for (final index in [1, 2, 0]) {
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
}
