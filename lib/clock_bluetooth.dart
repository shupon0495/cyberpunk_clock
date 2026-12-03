import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_ble/universal_ble.dart';

class RegisteredClock {
  const new(this.id, this.name);

  final String id;
  final String name;
}

class ClockBluetooth extends ChangeNotifier {
  new(this._preferences) {
    final saved = _preferences?.getStringList(_registrationKey);
    if (saved != null && saved.length == 2 && saved.first.isNotEmpty) {
      _clock = RegisteredClock(saved.first, saved.last);
    }
  }

  static const _registrationKey = 'registered_clock';
  static const _permissions = MethodChannel('cyberpunk_clock/ble_permissions');
  static const _serviceId = '259d5ef0-65d6-40b3-8973-6706abb961de';
  static const _writeId = '259d5ef1-65d6-40b3-8973-6706abb961de';
  static const _operationTimeout = Duration(seconds: 10);

  final SharedPreferences? _preferences;
  final _devices = <String, BleDevice>{};
  // Cancelled by _stopScan when scanning ends or registration is left.
  // ignore: cancel_subscriptions
  StreamSubscription<BleDevice>? _scan;
  // Cancelled by _cancelConnectionListener before reconnecting or disposing.
  // ignore: cancel_subscriptions
  StreamSubscription<bool>? _connection;
  Timer? _scanTimer;
  Future<void>? _operation;
  RegisteredClock? _clock;
  String? _connectedId;
  bool _closed = false;
  String? _message;

  RegisteredClock? get clock => _clock;
  Iterable<BleDevice> get devices => _devices.values;
  bool get busy => _operation != null;
  bool get scanning => _scan != null;
  bool get connected => _connectedId != null;
  String? get message => _message;

  bool get supported =>
      !kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.linux,
        TargetPlatform.windows,
      }.contains(defaultTargetPlatform);

  static String label(BleDevice device) {
    final name = device.name;
    return name == null || name.isEmpty ? 'Unnamed BLE device' : name;
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> _run(String message, Future<void> Function() action) async {
    if (_closed || busy || !supported) return;
    _message = message;
    final operation = Future<void>.microtask(action);
    _operation = operation;
    _notify();
    try {
      await operation;
    } on Object catch (error) {
      _message = 'Bluetooth operation failed: $error';
    } finally {
      _operation = null;
      _notify();
    }
  }

  Future<void> _checkBluetooth() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final granted =
          await _permissions.invokeMethod<bool>('requestScanPermissions') ??
          false;
      if (!granted) {
        throw StateError('Allow Bluetooth access in Android app settings.');
      }
    }
    final availability = await UniversalBle.getBluetoothAvailabilityState();
    if (availability != AvailabilityState.poweredOn) {
      throw StateError(switch (availability) {
        AvailabilityState.poweredOff => 'Turn on Bluetooth and try again.',
        AvailabilityState.unauthorized => 'Allow Bluetooth access to continue.',
        AvailabilityState.unsupported =>
          'No Bluetooth LE adapter is available.',
        _ => 'Bluetooth is not ready. Check the system Bluetooth service.',
      });
    }
  }

  Future<void> startScan() => _run('Checking Bluetooth…', () async {
    await _checkBluetooth();
    _devices.clear();
    _scan = UniversalBle.scanStream.listen((device) {
      if (device.connectable != false) {
        _devices[device.deviceId] = device;
        _notify();
      }
    });
    try {
      await UniversalBle.startScan().timeout(_operationTimeout);
    } on Object {
      await _stopScan();
      rethrow;
    }
    _message = 'Scanning…';
    if (!_closed) _scanTimer = Timer(_operationTimeout, stopScan);
  });

  Future<void> stopScan() => _run('Stopping scan…', () async {
    await _stopScan();
    _message = _devices.isEmpty
        ? 'No BLE devices found.'
        : 'Select your clock to register it.';
  });

  Future<void> leaveRegistration() async {
    try {
      await _operation;
    } on Object {
      // The operation reports its own error.
    }
    if (!_closed && scanning) await stopScan();
  }

  Future<void> _stopScan() async {
    _scanTimer?.cancel();
    final scan = _scan;
    if (scan == null) return;
    _scan = null;
    unawaited(scan.cancel());
    await UniversalBle.stopScan().timeout(_operationTimeout);
  }

  Future<void> register(BleDevice device) =>
      _run('Checking ${label(device)}…', () async {
        if (_clock != null) return;
        final clock = RegisteredClock(device.deviceId, label(device));
        await _stopScan();
        await _connect(clock.id);
        await _disconnect(clock.id);
        final preferences = _preferences;
        if (preferences == null ||
            !await preferences.setStringList(_registrationKey, [
              clock.id,
              clock.name,
            ])) {
          throw StateError('Could not save the clock registration.');
        }
        _clock = clock;
        _message = 'Clock registered. Connect from Home.';
      });

  Future<void> connect() => _run('Connecting…', () async {
    final clock = _clock;
    if (clock == null || connected) return;
    await _stopScan();
    await _checkBluetooth();
    await _connect(clock.id);
    _message = 'Connected. Ready to send PING.';
  });

  Future<void> _connect(String id) async {
    _cancelConnectionListener();
    var connectionLost = false;
    _connection = UniversalBle.connectionStream(id).listen((isConnected) {
      if (isConnected) return;
      connectionLost = true;
      if (_connectedId == id) {
        _connectedId = null;
        _message = 'Disconnected.';
        _notify();
      }
    });
    try {
      await UniversalBle.connect(id, timeout: const Duration(seconds: 15));
      final services = await UniversalBle.discoverServices(
        id,
        timeout: _operationTimeout,
      );
      final canWrite = services
          .where((service) => service.uuid == _serviceId)
          .expand((service) => service.characteristics)
          .any(
            (characteristic) =>
                characteristic.uuid == _writeId &&
                characteristic.properties.contains(
                  CharacteristicProperty.write,
                ),
          );
      if (connectionLost || !canWrite) {
        throw StateError(
          connectionLost ? 'Connection lost.' : 'Clock service unavailable.',
        );
      }
      _connectedId = id;
    } on Object {
      _cancelConnectionListener();
      await _disconnectQuietly(id);
      rethrow;
    }
  }

  Future<void> sendPing() => _run('Sending PING…', () async {
    final id = _connectedId;
    if (id == null) return;
    await UniversalBle.write(
      id,
      _serviceId,
      _writeId,
      utf8.encode('PING'),
      timeout: _operationTimeout,
    );
    if (_connectedId == id) _message = 'PING sent. GATT write acknowledged.';
  });

  Future<void> disconnect() => _run('Disconnecting…', () async {
    final id = _connectedId;
    if (id != null) await _disconnect(id);
    _message = 'Disconnected.';
  });

  Future<void> _disconnect(String id) async {
    await UniversalBle.disconnect(id, timeout: _operationTimeout);
    _connectedId = null;
    _cancelConnectionListener();
  }

  void _cancelConnectionListener() {
    final connection = _connection;
    _connection = null;
    unawaited(connection?.cancel());
  }

  Future<void> _disconnectQuietly(String deviceId) async {
    try {
      await UniversalBle.disconnect(deviceId, timeout: _operationTimeout);
    } on Exception catch (error) {
      debugPrint('BLE disconnect cleanup failed: $error');
    }
  }

  Future<void> _cleanup() async {
    try {
      await _operation;
    } on Object {
      // Continue cleanup after a failed operation.
    }
    try {
      await _stopScan();
    } on Object catch (error) {
      debugPrint('BLE scan cleanup failed: $error');
    }
    _cancelConnectionListener();
    final id = _connectedId;
    if (id != null) await _disconnectQuietly(id);
  }

  @override
  void dispose() {
    _closed = true;
    _scanTimer?.cancel();
    unawaited(_cleanup());
    super.dispose();
  }
}
