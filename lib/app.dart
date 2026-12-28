import 'package:cyberpunk_clock/providers/ble/state/ble_controller_provider.dart';
import 'package:cyberpunk_clock/router/app_router.dart';
import 'package:cyberpunk_clock/settings/appearance.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class App extends ConsumerWidget {
  const new({required this.preferences, super.key});

  final SharedPreferences preferences;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(bleControllerProvider, (_, _) {});
    final appearance = Appearance.load(preferences);
    return MaterialApp.router(
      title: 'KEIKO',
      debugShowCheckedModeBanner: false,
      theme: appearance.theme(Brightness.light),
      darkTheme: appearance.theme(Brightness.dark),
      themeMode: appearance.mode,
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}
