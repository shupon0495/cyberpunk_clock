import 'package:cyberpunk_clock/ble_demo_page.dart';
// Keep compatibility with the project's minimum Flutter SDK.
// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

void main() {
  runApp(const MyApp());
}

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

final _router = GoRouter(
  routes: [
    ShellRoute(
      builder: (context, state, child) => _NavigationShell(
        selectedIndex: _Tab.values.indexWhere(
          (tab) => tab.path == state.fullPath,
        ),
        child: child,
      ),
      routes: [
        for (final tab in _Tab.values)
          GoRoute(
            path: tab.path,
            builder: (context, state) => tab == _Tab.settings
                ? const BleDemoPage()
                : Center(child: Text(tab.label)),
          ),
      ],
    ),
  ],
);

class MyApp extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Cyberpunk Clock',
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.deepPurple)),
      routerConfig: _router,
    );
  }
}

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
