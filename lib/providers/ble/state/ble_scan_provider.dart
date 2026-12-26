import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_scan_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:universal_ble/universal_ble.dart' show UniversalBleException;

part 'ble_scan_provider.g.dart';

@riverpod
class BleScan extends _$BleScan {
  StreamSubscription<BleScannedDevice>? _scanSubscription;

  @override
  BleScanState build() {
    final bleService = ref.read(bleServiceProvider);
    ref.onDispose(() {
      unawaited(_scanSubscription?.cancel());
      _scanSubscription = null;
      if (state.isScanning) {
        unawaited(bleService.stopScan());
      }
    });
    return const BleScanState();
  }

  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
  }) async {
    if (state.isScanning) return;

    final bleService = ref.read(bleServiceProvider);

    await _scanSubscription?.cancel();
    _scanSubscription = null;

    state = state.copyWith(
      devices: const [],
      isScanning: true,
      clearError: true,
    );

    _scanSubscription = bleService.scanStream.listen(
      _onDeviceDiscovered,
      onError: (Object error) {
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
      if (!ref.mounted) return;
      state = state.copyWith(hasScanned: true);
    } on Object catch (error) {
      await _scanSubscription?.cancel();
      _scanSubscription = null;
      if (!ref.mounted) return;
      state = state.copyWith(
        isScanning: false,
        errorMessage: _formatError(error),
      );
    }
  }

  Future<void> stopScan() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;

    if (!state.isScanning) return;

    final bleService = ref.read(bleServiceProvider);
    try {
      await bleService.stopScan();
      if (!ref.mounted) return;
      state = state.copyWith(isScanning: false);
    } on Object catch (error) {
      if (!ref.mounted) return;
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
    if (error is UniversalBleException) {
      return error.message.isNotEmpty ? error.message : error.code.name;
    }
    return error.toString();
  }
}
