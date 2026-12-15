import 'package:cyberpunk_clock/ble_demo_page.dart';
import 'package:cyberpunk_clock/clock_page.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

enum _Tab {
  clock('/', 'Clock', Icons.schedule),
  alarm('/alarm', 'Alarm', Icons.alarm),
  timer('/timer', 'Timer', Icons.timer_outlined),
  settings('/settings', 'Settings', Icons.settings_outlined);

  new(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

const bluetoothSettingsPath = '/settings/bluetooth';

GoRouter createRouter(WidgetBuilder settingsBuilder) => GoRouter(
  routes: [
    ShellRoute(
      builder: (context, state, child) => _NavigationShell(
        selectedIndex: _Tab.values.indexWhere(
          (tab) =>
              tab.path == state.fullPath ||
              (tab == _Tab.settings && state.fullPath == bluetoothSettingsPath),
        ),
        child: child,
      ),
      routes: [
        for (final tab in _Tab.values)
          GoRoute(
            path: tab.path,
            builder: (context, state) {
              if (tab == _Tab.clock) return const ClockPage();
              if (tab == _Tab.settings) return settingsBuilder(context);
              return Center(child: Text(tab.label));
            },
            routes: [
              if (tab == _Tab.settings)
                GoRoute(
                  path: 'bluetooth',
                  builder: (context, state) => const BleDemoPage(),
                ),
            ],
          ),
      ],
    ),
  ],
);

class _NavigationShell extends StatelessWidget {
  const new({required this.selectedIndex, required this.child});

  final int selectedIndex;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) => context.go(_Tab.values[index].path),
        destinations: [
          for (final tab in _Tab.values)
            NavigationDestination(icon: Icon(tab.icon), label: tab.label),
        ],
      ),
    );
  }
}
