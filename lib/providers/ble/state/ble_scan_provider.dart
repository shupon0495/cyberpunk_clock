import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_scan_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_scan_provider.g.dart';

final Provider<_BleScanCoordinator> _bleScanCoordinatorProvider =
    Provider<_BleScanCoordinator>((ref) => _BleScanCoordinator());

class _BleScanCoordinator {
  Future<void> _queue = Future<void>.value();
  int latestGeneration = 0;
  bool isNativeScanActive = false;

  int nextGeneration() => ++latestGeneration;

  Future<T> enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } on Object catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }
}

@riverpod
class BleScan extends _$BleScan {
  StreamSubscription<BleScannedDevice>? _scanSubscription;
  bool _isStartingScan = false;

  @override
  BleScanState build() {
    final bleService = ref.read(bleServiceProvider);
    final coordinator = ref.read(_bleScanCoordinatorProvider);
    ref.onDispose(() {
      final hadPendingStart = _isStartingScan;
      final hadSubscription = _scanSubscription != null;
      _isStartingScan = false;
      unawaited(_scanSubscription?.cancel());
      _scanSubscription = null;

      if (!hadPendingStart &&
          !hadSubscription &&
          !coordinator.isNativeScanActive) {
        return;
      }

      coordinator.nextGeneration();
      if (!hadPendingStart && coordinator.isNativeScanActive) {
        unawaited(
          coordinator.enqueue(() async {
            if (!coordinator.isNativeScanActive) return;
            try {
              await bleService.stopScan();
              coordinator.isNativeScanActive = false;
            } on Object catch (_) {}
          }),
        );
      }
    });
    return const BleScanState();
  }

  Future<void> startScan({
    List<String>? serviceUuids,
    bool skipDuplicates = false,
  }) async {
    if (_scanSubscription != null || _isStartingScan) return;

    final coordinator = ref.read(_bleScanCoordinatorProvider);
    final bleService = ref.read(bleServiceProvider);
    final opGen = coordinator.nextGeneration();
    _isStartingScan = true;

    state = state.copyWith(
      devices: const [],
      isScanning: true,
      clearError: true,
    );

    await coordinator.enqueue(() async {
      if (!ref.mounted || coordinator.latestGeneration != opGen) return;

      _scanSubscription = bleService.scanStream.listen(
        _onDeviceDiscovered,
        onError: (Object error) {
          if (coordinator.latestGeneration != opGen) return;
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
        if (coordinator.latestGeneration != opGen) return;
        _isStartingScan = false;
        await _scanSubscription?.cancel();
        if (coordinator.latestGeneration != opGen) return;
        _scanSubscription = null;
        if (!ref.mounted) return;
        state = state.copyWith(
          isScanning: false,
          errorMessage: _formatError(error),
        );
        return;
      }

      if (!ref.mounted || coordinator.latestGeneration != opGen) {
        coordinator.isNativeScanActive = true;
        try {
          await bleService.stopScan();
          coordinator.isNativeScanActive = false;
        } on Object catch (_) {
          // Keep isNativeScanActive = true so subsequent stopScan/onDispose
          // can still attempt cleanup.
        }
        return;
      }

      _isStartingScan = false;
      coordinator.isNativeScanActive = true;
      state = state.copyWith(hasScanned: true);
    });
  }

  Future<void> stopScan() async {
    final coordinator = ref.read(_bleScanCoordinatorProvider);
    final shouldCancelStart = _isStartingScan;
    final shouldStopNative = coordinator.isNativeScanActive;
    final hadSubscription = _scanSubscription != null;

    if (!shouldCancelStart && !shouldStopNative && !hadSubscription) {
      return;
    }

    final stopGen = coordinator.nextGeneration();
    _isStartingScan = false;
    await _scanSubscription?.cancel();
    _scanSubscription = null;

    if (!shouldStopNative) {
      if (!ref.mounted || coordinator.latestGeneration != stopGen) return;
      state = state.copyWith(isScanning: false);
      return;
    }

    final bleService = ref.read(bleServiceProvider);
    await coordinator.enqueue(() async {
      if (!coordinator.isNativeScanActive) {
        if (ref.mounted && coordinator.latestGeneration == stopGen) {
          state = state.copyWith(isScanning: false, clearError: true);
        }
        return;
      }
      try {
        await bleService.stopScan();
        coordinator.isNativeScanActive = false;
        if (!ref.mounted || coordinator.latestGeneration != stopGen) return;
        state = state.copyWith(isScanning: false, clearError: true);
      } on Object catch (error) {
        if (!ref.mounted || coordinator.latestGeneration != stopGen) return;
        state = state.copyWith(
          isScanning: false,
          errorMessage: _formatError(error),
        );
      }
    });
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
