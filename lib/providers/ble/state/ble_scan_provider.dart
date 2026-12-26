import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_scan_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_scan_provider.g.dart';

@riverpod
class BleScan extends _$BleScan {
  StreamSubscription<BleScannedDevice>? _scanSubscription;
  Future<void>? _pendingStart;
  int _scanOperationId = 0;
  bool _isStartingScan = false;
  bool _isNativeScanActive = false;

  @override
  BleScanState build() {
    final bleService = ref.read(bleServiceProvider);
    ref.onDispose(() {
      _scanOperationId++;
      final shouldStopNative = _isNativeScanActive;
      _isStartingScan = false;
      unawaited(_scanSubscription?.cancel());
      _scanSubscription = null;
      if (shouldStopNative) {
        _isNativeScanActive = false;
        unawaited(bleService.stopScan().catchError((Object _) {}));
      }
    });
    return const BleScanState();
  }

  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
  }) async {
    if (_scanSubscription != null || _isStartingScan) return;

    final opId = ++_scanOperationId;
    _isStartingScan = true;

    final previousStart = _pendingStart;
    final startCompleter = Completer<void>();
    _pendingStart = startCompleter.future;

    state = state.copyWith(
      devices: const [],
      isScanning: true,
      clearError: true,
    );

    try {
      if (previousStart != null) {
        await previousStart;
        if (!ref.mounted || _scanOperationId != opId) return;
      }

      final bleService = ref.read(bleServiceProvider);

      _scanSubscription = bleService.scanStream.listen(
        _onDeviceDiscovered,
        onError: (Object error) {
          if (_scanOperationId != opId) return;
          unawaited(_scanSubscription?.cancel());
          _scanSubscription = null;
          if (!ref.mounted) return;
          state = state.copyWith(
            isScanning: false,
            errorMessage: _formatError(error),
          );
        },
      );

      try {
        await bleService.startScan(
          serviceUuids: serviceUuids,
          skipDuplicates: skipDuplicates,
        );
      } on Object catch (error) {
        if (_scanOperationId != opId) return;
        _isStartingScan = false;
        await _scanSubscription?.cancel();
        if (_scanOperationId != opId) return;
        _scanSubscription = null;
        if (!ref.mounted) return;
        state = state.copyWith(
          isScanning: false,
          errorMessage: _formatError(error),
        );
        return;
      }

      if (!ref.mounted || _scanOperationId != opId) {
        if (!ref.mounted) {
          unawaited(bleService.stopScan().catchError((Object _) {}));
          return;
        }
        _isNativeScanActive = true;
        if (_isStartingScan) {
          try {
            await bleService.stopScan();
            _isNativeScanActive = false;
          } on Object catch (_) {
            // Keep _isNativeScanActive = true so the next start/stop or dispose
            // can clean up.
          }
          return;
        }
        await _stopNativeScan(_scanOperationId);
        return;
      }

      _isStartingScan = false;
      _isNativeScanActive = true;
      state = state.copyWith(hasScanned: true);
    } finally {
      if (!startCompleter.isCompleted) {
        startCompleter.complete();
      }
      if (identical(_pendingStart, startCompleter.future)) {
        _pendingStart = null;
      }
    }
  }

  Future<void> stopScan() async {
    final shouldCancelStart = _isStartingScan;
    final shouldStopNative = _isNativeScanActive;
    final hadSubscription = _scanSubscription != null;

    if (!shouldCancelStart && !shouldStopNative && !hadSubscription) {
      return;
    }

    final stopOpId = ++_scanOperationId;
    _isStartingScan = false;
    await _scanSubscription?.cancel();
    _scanSubscription = null;

    if (!shouldStopNative) {
      if (!ref.mounted || _scanOperationId != stopOpId) return;
      state = state.copyWith(isScanning: false);
      return;
    }

    await _stopNativeScan(stopOpId);
  }

  Future<void> _stopNativeScan(int stopOpId) async {
    final bleService = ref.read(bleServiceProvider);
    try {
      await bleService.stopScan();
      _isNativeScanActive = false;
      if (!ref.mounted || _scanOperationId != stopOpId) return;
      state = state.copyWith(isScanning: false, clearError: true);
    } on Object catch (error) {
      if (!ref.mounted || _scanOperationId != stopOpId) return;
      state = state.copyWith(
        isScanning: false,
        errorMessage: _formatError(error),
      );
    }
  }

  void clear() {
    state = state.copyWith(
      devices: const [],
      hasScanned: false,
      clearError: true,
    );
  }

  void _onDeviceDiscovered(BleScannedDevice device) {
    if (!ref.mounted) return;

    final updated = List<BleScannedDevice>.of(state.devices);
    final index = updated.indexWhere((d) => d.deviceId == device.deviceId);
    if (index >= 0) {
      updated[index] = device;
    } else {
      updated.add(device);
    }

    state = state.copyWith(
      devices: List<BleScannedDevice>.unmodifiable(updated),
    );
  }

  String _formatError(Object error) {
    if (error is BleException) {
      return error.displayMessage;
    }
    return error.toString();
  }
}
