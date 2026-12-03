import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

/// Foreground connection and write demo for a user-selected BLE peripheral.
class BleDemoPage extends StatefulWidget {
  /// Creates the Settings tab's demo page.
  const new({super.key});

  @override
  State<BleDemoPage> createState() => _BleDemoPageState();
}

class _BleDemoPageState extends State<BleDemoPage> {
  static const _permissions = MethodChannel('cyberpunk_clock/ble_permissions');
  static const _serviceId = '259d5ef0-65d6-40b3-8973-6706abb961de';
  static const _writeId = '259d5ef1-65d6-40b3-8973-6706abb961de';
  static const _operationTimeout = Duration(seconds: 10);

  // Native scanning is shared. A reopened tab waits for the old tab's cleanup.
  static Future<void>? _previousCleanup;

  final _devices = <String, BleDevice>{};
  StreamSubscription<BleDevice>? _scan;
  StreamSubscription<bool>? _connection;
  Timer? _scanTimer;
  Future<void>? _operation;
  BleDevice? _device;
  var _connected = false;
  var _canWrite = false;
  var _busy = false;
  var _status = 'Scan for a BLE device to begin.';

  bool get _supported =>
      !kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.linux,
        TargetPlatform.windows,
      }.contains(defaultTargetPlatform);

  void _run(Future<void> Function() action) {
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    _operation = _perform(action);
  }

  Future<void> _perform(Future<void> Function() action) async {
    try {
      await _previousCleanup;
      if (mounted) await action();
    } on Exception catch (error) {
      _status = 'Bluetooth operation failed: $error';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startScan() async {
    setState(() => _status = 'Checking Bluetooth…');
    if (defaultTargetPlatform == TargetPlatform.android) {
      final granted =
          await _permissions.invokeMethod<bool>('requestScanPermissions') ??
          false;
      if (!mounted) return;
      if (!granted) {
        _status = 'Allow Bluetooth scanning in Android app settings.';
        return;
      }
    }

    final availability = await UniversalBle.getBluetoothAvailabilityState();
    if (!mounted) return;
    if (availability != AvailabilityState.poweredOn) {
      _status = switch (availability) {
        AvailabilityState.poweredOff => 'Turn on Bluetooth and try again.',
        AvailabilityState.unauthorized => 'Allow Bluetooth access to continue.',
        AvailabilityState.unsupported =>
          'No Bluetooth LE adapter is available.',
        _ => 'Bluetooth is not ready. Check the system Bluetooth service.',
      };
      return;
    }

    setState(() {
      _devices.clear();
      _status = 'Scanning…';
    });
    _scan = UniversalBle.scanStream.listen((device) {
      if (mounted && device.connectable != false) {
        setState(() => _devices[device.deviceId] = device);
      }
    });
    try {
      await UniversalBle.startScan().timeout(_operationTimeout);
    } on Exception {
      await _stopScan();
      rethrow;
    }
    if (!mounted) return;
    _scanTimer = Timer(_operationTimeout, () => _run(_finishScan));
  }

  Future<void> _finishScan() async {
    await _stopScan();
    _status = _devices.isEmpty
        ? 'No BLE devices found.'
        : 'Select a device to connect.';
  }

  Future<void> _stopScan() async {
    _scanTimer?.cancel();
    if (_scan == null) return;
    unawaited(_scan?.cancel());
    _scan = null;
    await UniversalBle.stopScan().timeout(_operationTimeout);
  }

  Future<void> _connect(BleDevice device) async {
    setState(() {
      _device = device;
      _status = 'Connecting to ${_label(device)}…';
    });
    try {
      await _stopScan();
      if (!mounted) return;
      _connection = UniversalBle.connectionStream(device.deviceId)
          .listen((connected) {
            if (mounted && !connected && _connected && _device == device) {
              unawaited(_clearSelection('Disconnected.'));
            }
          });
      await UniversalBle.connect(
        device.deviceId,
        timeout: const Duration(seconds: 15),
      );
    } on Exception catch (error) {
      await _clearSelection('Connection failed: $error');
      await _disconnectQuietly(device.deviceId);
      return;
    }
    if (!mounted) return;

    setState(() {
      _connected = true;
      _status = 'Connected. Checking for the demo service…';
    });
    try {
      final services = await UniversalBle.discoverServices(
        device.deviceId,
        timeout: _operationTimeout,
      );
      if (!mounted || _device != device) return;
      _canWrite = services
          .where((service) => service.uuid == _serviceId)
          .expand((service) => service.characteristics)
          .any(
            (characteristic) =>
                characteristic.uuid == _writeId &&
                characteristic.properties.contains(
                  CharacteristicProperty.write,
                ),
          );
      _status = _canWrite
          ? 'Connected. Ready to send PING.'
          : 'Connected. Demo write characteristic unavailable.';
    } on Exception catch (error) {
      if (mounted && _device == device) {
        _status = 'Connected. Service discovery failed: $error';
      }
    }
  }

  Future<void> _send(BleDevice device) async {
    setState(() => _status = 'Sending PING…');
    try {
      await UniversalBle.write(
        device.deviceId,
        _serviceId,
        _writeId,
        utf8.encode('PING'),
        timeout: _operationTimeout,
      );
      if (_device == device) _status = 'PING sent. GATT write acknowledged.';
    } on Exception catch (error) {
      if (_device == device) _status = 'Write failed: $error';
    }
  }

  Future<void> _disconnect(BleDevice device) async {
    await UniversalBle.disconnect(device.deviceId, timeout: _operationTimeout);
    if (_device == device) await _clearSelection('Disconnected.');
  }

  Future<void> _clearSelection(String status) async {
    final connection = _connection;
    _connection = null;
    if (mounted) {
      setState(() {
        _device = null;
        _connected = false;
        _canWrite = false;
        _status = status;
      });
    }
    await connection?.cancel();
  }

  Future<void> _disconnectQuietly(String deviceId) async {
    try {
      await UniversalBle.disconnect(deviceId, timeout: _operationTimeout);
    } on Exception catch (error) {
      debugPrint('BLE disconnect cleanup failed: $error');
    }
  }

  Future<void> _disposeBle() async {
    await _operation;
    try {
      await _stopScan();
    } on Exception catch (error) {
      debugPrint('BLE scan cleanup failed: $error');
    }
    await _connection?.cancel();
    final device = _device;
    if (device != null) await _disconnectQuietly(device.deviceId);
  }

  String _label(BleDevice device) {
    final name = device.name;
    return name == null || name.isEmpty ? 'Unnamed BLE device' : name;
  }

  @override
  void dispose() {
    _scanTimer?.cancel();
    final cleanup = _disposeBle();
    _previousCleanup = cleanup;
    unawaited(
      cleanup.whenComplete(() {
        if (identical(_previousCleanup, cleanup)) _previousCleanup = null;
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final device = _device;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            BackButton(onPressed: () => context.pop()),
            Flexible(
              child: Text(
                'Bluetooth connection',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (!_supported)
          const Text('The BLE demo is available on Android, Linux and Windows.')
        else ...[
          if (defaultTargetPlatform != TargetPlatform.android)
            const Text(
              'On the Android phone, start connectable BLE advertising '
              'in nRF Connect, then select the phone below.',
            ),
          Text(_status, semanticsLabel: 'Bluetooth: $_status'),
          const SizedBox(height: 12),
          if (device == null) ...[
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _run(_scan == null ? _startScan : _finishScan),
              child: Text(_scan == null ? 'Scan for BLE devices' : 'Stop scan'),
            ),
            for (final result in _devices.values)
              ListTile(
                title: Text(_label(result)),
                subtitle: Text(result.deviceId),
                trailing: result.rssi == null
                    ? null
                    : Text('${result.rssi} dBm'),
                onTap: _busy ? null : () => _run(() => _connect(result)),
              ),
          ] else ...[
            Text(_label(device)),
            FilledButton(
              onPressed: _busy || !_canWrite
                  ? null
                  : () => _run(() => _send(device)),
              child: const Text('Send PING'),
            ),
            OutlinedButton(
              onPressed: _busy || !_connected
                  ? null
                  : () => _run(() => _disconnect(device)),
              child: const Text('Disconnect'),
            ),
          ],
        ],
      ],
    );
  }
}
