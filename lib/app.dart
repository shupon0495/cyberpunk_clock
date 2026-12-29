import 'package:cyberpunk_clock/models/theme/appearance.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/theme/state/theme_provider.dart';
import 'package:cyberpunk_clock/router/app_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class App extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(bleControllerProvider, (_, _) {});
    final appearance =
        ref.watch(themeControllerProvider).asData?.value ?? const Appearance();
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
