import 'dart:async';

import 'package:cyberpunk_clock/clock_bluetooth.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ClockRegistrationPage extends StatefulWidget {
  const new({required this.bluetooth, super.key});

  final ClockBluetooth bluetooth;

  @override
  State<ClockRegistrationPage> createState() => _ClockRegistrationPageState();
}

class _ClockRegistrationPageState extends State<ClockRegistrationPage> {
  @override
  void dispose() {
    unawaited(widget.bluetooth.leaveRegistration());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bluetooth = widget.bluetooth;
    return ListenableBuilder(
      listenable: bluetooth,
      builder: (context, child) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              BackButton(onPressed: () => context.pop()),
              Flexible(
                child: Text(
                  'Register a clock',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!bluetooth.supported)
            const Text('Clock registration is unavailable on this platform.')
          else if (bluetooth.clock case final clock?) ...[
            Text(clock.name),
            const Text('Clock registered. Connect from Home.'),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Go to Home'),
            ),
          ] else ...[
            Text(bluetooth.message ?? 'Scan for your clock to register it.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: bluetooth.busy
                  ? null
                  : bluetooth.scanning
                  ? bluetooth.stopScan
                  : bluetooth.startScan,
              child: Text(
                bluetooth.scanning ? 'Stop scan' : 'Scan for BLE devices',
              ),
            ),
            for (final device in bluetooth.devices)
              ListTile(
                title: Text(ClockBluetooth.label(device)),
                subtitle: Text(device.deviceId),
                onTap: bluetooth.busy ? null : () => bluetooth.register(device),
              ),
          ],
        ],
      ),
    );
  }
}

class ClockHomePage extends StatelessWidget {
  const new({
    required this.bluetooth,
    required this.registrationPath,
    super.key,
  });

  final ClockBluetooth bluetooth;
  final String registrationPath;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: bluetooth,
    builder: (context, child) {
      final clock = bluetooth.clock;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Home', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          if (!bluetooth.supported)
            const Text('Bluetooth is unavailable on this platform.')
          else if (clock == null) ...[
            const Text('Register your clock to get started.'),
            FilledButton(
              onPressed: () => context.go(registrationPath),
              child: const Text('Register a clock'),
            ),
          ] else ...[
            Text(clock.name),
            Text(bluetooth.connected ? 'Connected' : 'Disconnected'),
            if (bluetooth.message case final message?) Text(message),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: bluetooth.busy
                  ? null
                  : bluetooth.connected
                  ? bluetooth.disconnect
                  : bluetooth.connect,
              child: Text(bluetooth.connected ? 'Disconnect' : 'Connect'),
            ),
            if (bluetooth.connected)
              OutlinedButton(
                onPressed: bluetooth.busy ? null : bluetooth.sendPing,
                child: const Text('Send PING'),
              ),
          ],
        ],
      );
    },
  );
}
