import 'package:cyberpunk_clock/clock_display_schedule.dart';
import 'package:cyberpunk_clock/clock_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    clockDisplaySchedule
      ..clear()
      ..add(<Object>[ClockDisplayType.time.label, defaultDisplaySeconds]);
  });

  testWidgets('shows placeholder device data and a scrollable schedule', (
    tester,
  ) async {
    await _pumpClockPage(tester);

    expect(find.byKey(const ValueKey('clock-page-scroll')), findsOneWidget);
    expect(find.text('12:34'), findsOneWidget);
    expect(find.text('82%'), findsOneWidget);
    expect(find.text(placeholderConnectionStatus.label), findsOneWidget);
    expect(find.text('表示例: 12:34'), findsOneWidget);

    final batteryIndicator = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(batteryIndicator.value, 0.82);

    expect(_button(tester, 'schedule-0-decrease').onPressed, isNull);
    expect(_button(tester, 'schedule-0-increase').onPressed, isNull);
    expect(_button(tester, 'schedule-0-delete').onPressed, isNull);
  });

  test('uses gray, accent, and green connection status colors', () {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xff00e5c5),
      brightness: Brightness.dark,
    );
    final disconnected = DeviceConnectionStatus.notConnected.colorFor(
      colorScheme,
    );
    final paired = DeviceConnectionStatus.paired.colorFor(colorScheme);
    final connecting = DeviceConnectionStatus.connecting.colorFor(colorScheme);

    expect(disconnected, colorScheme.onSurfaceVariant);
    expect(paired, colorScheme.primary);
    expect(connecting.green, greaterThan(connecting.red));
    expect(connecting.green, greaterThan(connecting.blue));
    expect(connecting, isNot(paired));
  });

  testWidgets('adds an item, updates its duration, and protects the last row', (
    tester,
  ) async {
    await _pumpClockPage(tester);

    await tester.tap(find.byKey(const ValueKey('add-display-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-temperature')));
    await tester.pumpAndSettle();

    expect(clockDisplaySchedule, [
      [ClockDisplayType.time.label, defaultDisplaySeconds],
      [ClockDisplayType.temperature.label, defaultDisplaySeconds],
    ]);
    expect(find.text('表示例: 23.5 °C'), findsOneWidget);
    expect(_button(tester, 'schedule-0-decrease').onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('schedule-0-decrease')));
    await tester.pump();
    expect(clockDisplaySchedule[0][1], 4);

    final lastDelete = find.byKey(const ValueKey('schedule-1-delete'));
    await tester.ensureVisible(lastDelete);
    await tester.pumpAndSettle();
    await tester.tap(lastDelete);
    await tester.pumpAndSettle();

    expect(clockDisplaySchedule, [
      [ClockDisplayType.time.label, 4],
    ]);
    expect(_button(tester, 'schedule-0-decrease').onPressed, isNull);
    expect(_button(tester, 'schedule-0-increase').onPressed, isNull);
    expect(_button(tester, 'schedule-0-delete').onPressed, isNull);
  });

  testWidgets('moves schedule rows and keeps the global order in sync', (
    tester,
  ) async {
    await _pumpClockPage(tester);
    await tester.tap(find.byKey(const ValueKey('add-display-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-temperature')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('schedule-0-move-down')));
    await tester.pump();

    expect(clockDisplaySchedule, [
      [ClockDisplayType.temperature.label, defaultDisplaySeconds],
      [ClockDisplayType.time.label, defaultDisplaySeconds],
    ]);
  });
}

Future<void> _pumpClockPage(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ClockPage())));
}

IconButton _button(WidgetTester tester, String key) =>
    tester.widget<IconButton>(find.byKey(ValueKey(key)));
