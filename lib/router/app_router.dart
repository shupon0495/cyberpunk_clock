import 'package:cyberpunk_clock/layouts/app_shell.dart';
import 'package:cyberpunk_clock/pages/devices/device_scan_page.dart';
import 'package:cyberpunk_clock/pages/devices/devices_page.dart';
import 'package:cyberpunk_clock/pages/home/home_page.dart';
import 'package:cyberpunk_clock/pages/settings/settings_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/devices'),
      GoRoute(path: '/device', redirect: (_, _) => '/devices'),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/devices',
            builder: (context, state) => const DevicesPage(),
            routes: [
              GoRoute(
                path: 'scan',
                builder: (context, state) => const DeviceScanPage(),
              ),
            ],
          ),
          GoRoute(
            path: '/home',
            builder: (context, state) => HomePage(
              initialDeviceId: state.uri.queryParameters['deviceId'],
            ),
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
