import 'package:cyberpunk_clock/widgets/ble/ble_status_banner.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class AppShell extends StatelessWidget {
  const new({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isTopRoute = location == '/devices';
    final isSettingsRoute = location.startsWith('/settings');
    final isScanRoute = location == '/devices/scan';

    final title = switch (location) {
      '/devices/scan' => '機器を検索',
      '/settings' => '設定',
      _ => 'KEIKO',
    };

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: isTopRoute
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: '戻る',
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/devices');
                  }
                },
              ),
        title: Text(title),
        actions: [
          if (!isSettingsRoute && !isScanRoute)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: '設定',
              onPressed: () => context.push('/settings'),
            ),
        ],
      ),
      body: Column(
        children: [
          const BleStatusBanner(),
          Expanded(child: child),
        ],
      ),
    );
  }
}
