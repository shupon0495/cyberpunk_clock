import 'package:cyberpunk_clock/layouts/app_shell.dart';
import 'package:cyberpunk_clock/pages/devices/devices_page.dart';
import 'package:cyberpunk_clock/pages/home/home_page.dart';
import 'package:cyberpunk_clock/pages/settings/settings_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) => '/device',
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: '/device',
            builder: (context, state) => const DevicesPage(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsPage(),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
