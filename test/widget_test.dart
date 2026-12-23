import 'package:cyberpunk_clock/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('KEIKO starts with the saved theme', (tester) async {
    SharedPreferences.setMockInitialValues({
      'appearance': 'dark,#123456,orbitron',
    });
    await app.main();
    await tester.pumpAndSettle();

    final title = find.text('KEIKO');
    expect(title, findsOneWidget);
    expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
  });
}
