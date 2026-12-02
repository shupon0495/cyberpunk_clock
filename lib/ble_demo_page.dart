import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:material_ui/material_ui.dart';

/// Foreground connection and write demo for a user-selected BLE peripheral.
class BleDemoPage extends StatefulWidget {
  /// Creates the Settings tab's demo page.
  const new({super.key});

  @override
  State<BleDemoPage> createState() => _BleDemoPageState();
}

class _BleDemoPageState extends State<BleDemoPage> {
  static const _permissions = MethodChannel('cyberpunk_clock/ble_permissions');
  static final _serviceId = Uuid.parse('259d5ef0-65d6-40b3-8973-6706abb961de');
  static final _writeId = Uuid.parse('259d5ef1-65d6-40b3-8973-6706abb961de');

  late final _ble = FlutterReactiveBle();
  final _devices = <String, DiscoveredDevice>{};
  StreamSubscription<DiscoveredDevice>? _scan;
  StreamSubscription<ConnectionStateUpdate>? _connection;
  Timer? _scanTimer;
  DiscoveredDevice? _device;
  Characteristic? _writer;
  var _status = 'Scan for a BLE device to begin.';
  var _busy = false;
  var _session = 0;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _startScan() async {
    setState(() {
      _busy = true;
      _status = 'Checking Bluetooth…';
    });
    try {
      final granted =
          await _permissions.invokeMethod<bool>('requestScanPermissions') ??
          false;
      if (!mounted) return;
      if (!granted) {
        _status = 'Allow Bluetooth scanning in Android app settings.';
        return;
      }

      final status = await _ble.statusStream
          .where((status) => status != BleStatus.unknown)
          .timeout(const Duration(seconds: 5))
          .first;
      if (!mounted) return;
      if (status != BleStatus.ready) {
        _status = switch (status) {
          BleStatus.poweredOff => 'Turn on Bluetooth and try again.',
          BleStatus.locationServicesDisabled =>
            'Turn on Android Location and try again.',
          BleStatus.unauthorized => 'Allow Bluetooth in Android app settings.',
          BleStatus.unsupported =>
            'Bluetooth LE is unavailable on this device.',
          _ => 'Bluetooth is not ready. Try again.',
        };
        return;
      }

      _devices.clear();
      _status = 'Scanning…';
      _scan = _ble
          .scanForDevices(withServices: [])
          .listen(
            (device) => setState(() => _devices[device.id] = device),
            onError: (Object error) {
              unawaited(_finishScan('Scan failed: $error'));
            },
            onDone: () => unawaited(_finishScan(_scanSummary)),
          );
      _scanTimer = Timer(
        const Duration(seconds: 10),
        () => unawaited(_finishScan(_scanSummary)),
      );
    } on PlatformException catch (error) {
      if (mounted) _status = error.message ?? 'Bluetooth is unavailable.';
    } on Exception catch (error) {
      if (mounted) _status = 'Could not start scanning: $error';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _scanSummary => _devices.isEmpty
      ? 'No BLE devices found.'
      : 'Select a device to connect.';

  Future<void> _stopScan() async {
    _scanTimer?.cancel();
    final scan = _scan;
    _scan = null;
    await scan?.cancel();
  }

  Future<void> _finishScan(String status) async {
    if (!mounted || _scan == null) return;
    setState(() {
      _busy = true;
      _status = status;
    });
    try {
      await _stopScan();
    } on Exception catch (error) {
      if (mounted) _status = 'Could not stop the scan: $error';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect(DiscoveredDevice device) async {
    final session = ++_session;
    setState(() {
      _device = device;
      _status = 'Connecting to ${_label(device)}…';
    });
    try {
      await _stopScan();
      if (!_current(session)) return;
      _connection = _ble
          .connectToDevice(
            id: device.id,
            connectionTimeout: const Duration(seconds: 12),
          )
          .listen(
            (update) {
              if (!_current(session)) return;
              if (update.connectionState == DeviceConnectionState.connected) {
                unawaited(_findWriter(device, session));
              } else if (update.connectionState ==
                  DeviceConnectionState.disconnected) {
                final failure = update.failure;
                unawaited(
                  _disconnect(
                    failure == null
                        ? 'Disconnected.'
                        : 'Connection failed: $failure',
                  ),
                );
              }
            },
            onError: (Object error) {
              if (_current(session)) {
                unawaited(_disconnect('Connection failed: $error'));
              }
            },
            onDone: () {
              if (_current(session)) unawaited(_disconnect('Disconnected.'));
            },
          );
    } on Exception catch (error) {
      if (_current(session)) await _disconnect('Connection failed: $error');
    }
  }

  bool _current(int session) => mounted && session == _session;

  Future<void> _findWriter(DiscoveredDevice device, int session) async {
    setState(() => _status = 'Connected. Checking for the demo service…');
    try {
      final services = await _ble
          .getDiscoveredServices(device.id)
          .timeout(const Duration(seconds: 10));
      if (!_current(session)) return;
      final writer = services
          .where((service) => service.id == _serviceId)
          .expand((service) => service.characteristics)
          .where((item) => item.id == _writeId && item.isWritableWithResponse)
          .firstOrNull;
      setState(() {
        _writer = writer;
        _status = writer == null
            ? 'Connected. Demo write characteristic unavailable.'
            : 'Connected. Ready to send PING.';
      });
    } on Exception catch (error) {
      if (_current(session)) {
        setState(() => _status = 'Connected. Service discovery failed: $error');
      }
    }
  }

  Future<void> _send() async {
    final writer = _writer;
    if (writer == null) return;
    final session = _session;
    setState(() {
      _busy = true;
      _status = 'Sending PING…';
    });
    try {
      await writer
          .write(utf8.encode('PING'))
          .timeout(const Duration(seconds: 5));
      if (_current(session)) _status = 'PING sent. GATT write acknowledged.';
    } on TimeoutException {
      if (_current(session)) {
        await _disconnect('Write timed out. Disconnected.');
      }
    } on Exception catch (error) {
      if (_current(session)) _status = 'Write failed: $error';
    } finally {
      if (_current(session)) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect(String status) async {
    final session = ++_session;
    final connection = _connection;
    _connection = null;
    setState(() {
      _writer = null;
      _busy = true;
      _status = status;
    });
    try {
      await connection?.cancel();
    } on Exception catch (error) {
      if (_current(session)) _status = 'Disconnect failed: $error';
    } finally {
      if (_current(session)) {
        setState(() {
          _device = null;
          _busy = false;
        });
      }
    }
  }

  String _label(DiscoveredDevice device) =>
      device.name.isEmpty ? 'Unnamed BLE device' : device.name;

  @override
  void dispose() {
    _session++;
    _scanTimer?.cancel();
    unawaited(_scan?.cancel());
    unawaited(_connection?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final device = _device;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        if (!_supported)
          const Text('The BLE demo is available on Android.')
        else ...[
          Text(_status, semanticsLabel: 'Bluetooth: $_status'),
          const SizedBox(height: 12),
          if (device == null) ...[
            FilledButton(
              onPressed: _busy
                  ? null
                  : _scan == null
                  ? _startScan
                  : () => _finishScan(_scanSummary),
              child: Text(_scan == null ? 'Scan for BLE devices' : 'Stop scan'),
            ),
            for (final result in _devices.values)
              ListTile(
                title: Text(_label(result)),
                subtitle: Text(result.id),
                trailing: Text('${result.rssi} dBm'),
                onTap: _busy ? null : () => _connect(result),
              ),
          ] else ...[
            Text(_label(device)),
            FilledButton(
              onPressed: _busy || _writer == null ? null : _send,
              child: const Text('Send PING'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _disconnect('Disconnected.'),
              child: const Text('Disconnect'),
            ),
          ],
        ],
      ],
    );
  }
}
