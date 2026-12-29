import 'dart:async';
import 'dart:typed_data';

import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:cyberpunk_clock/models/ble/ble_device_info.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_standard_uuids.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_battery_level_provider.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

class _BatterySubscriptionEntry {
  int? activeOwnerToken;
  Future<void>? pendingUnsubscribe;
}

class _BatterySubscriptionRegistry {
  int _nextToken = 0;
  final Map<String, _BatterySubscriptionEntry> _entries = {};

  int issueToken() => ++_nextToken;

  String keyOf(String deviceId, String serviceUuid, String characteristicUuid) {
    return '${deviceId.trim().toLowerCase()}|'
        '${BleStandardUuids.normalizeUuid(serviceUuid)}|'
        '${BleStandardUuids.normalizeUuid(characteristicUuid)}';
  }

  Future<void> acquireAndWaitForCleanup({
    required String key,
    required int token,
  }) async {
    final entry = _entries.putIfAbsent(key, _BatterySubscriptionEntry.new)
      ..activeOwnerToken = token;

    while (entry.pendingUnsubscribe != null) {
      await entry.pendingUnsubscribe;
    }
  }

  bool isCurrentOwner({required String key, required int token}) {
    return _entries[key]?.activeOwnerToken == token;
  }

  void releaseAndUnsubscribeIfUnowned({
    required String key,
    required int token,
    required bool shouldCallUnsubscribe,
    required Future<void> Function() performUnsubscribe,
  }) {
    final existing = _entries[key];
    if (existing != null && existing.activeOwnerToken == token) {
      existing.activeOwnerToken = null;
    }

    if (existing != null && existing.activeOwnerToken != null) {
      return;
    }

    if (!shouldCallUnsubscribe) {
      if (existing != null) {
        _pruneIfIdle(key, existing);
      }
      return;
    }

    final entry =
        existing ?? _entries.putIfAbsent(key, _BatterySubscriptionEntry.new);
    late final Future<void> future;
    future = performUnsubscribe().catchError((Object _) {}).whenComplete(() {
      if (identical(entry.pendingUnsubscribe, future)) {
        entry.pendingUnsubscribe = null;
        _pruneIfIdle(key, entry);
      }
    });
    entry.pendingUnsubscribe = future;
    unawaited(future);
  }

  void _pruneIfIdle(String key, _BatterySubscriptionEntry entry) {
    if (entry.activeOwnerToken == null && entry.pendingUnsubscribe == null) {
      _entries.remove(key);
    }
  }

  void clear() => _entries.clear();
}

final _batterySubscriptionRegistryProvider =
    Provider<_BatterySubscriptionRegistry>((ref) {
      final registry = _BatterySubscriptionRegistry();
      ref.onDispose(registry.clear);
      return registry;
    });

@Riverpod(retry: _noRetry)
Stream<int?> bleBatteryLevel(Ref ref) {
  final connectedDeviceId = ref.watch(
    bleControllerProvider.select(
      (state) => state.phase == BlePhase.connected ? state.deviceId : null,
    ),
  );
  if (connectedDeviceId == null || connectedDeviceId.trim().isEmpty) {
    return Stream<int?>.value(null);
  }

  final container = ref.container;
  final bleService = ref.watch(bleServiceProvider);
  final timeouts = ref.watch(bleTimeoutsProvider);
  final registry = ref.read(_batterySubscriptionRegistryProvider);
  final token = registry.issueToken();

  final controller = StreamController<int?>();
  var isDisposed = false;
  var isSubscribed = false;
  StreamSubscription<Uint8List>? valueSubscription;
  String? subscriptionKey;
  String? subscribedServiceUuid;
  String? subscribedCharacteristicUuid;

  bool isStillConnected() {
    try {
      final current = container.read(bleControllerProvider);
      return current.phase == BlePhase.connected &&
          current.deviceId == connectedDeviceId;
    } on Object catch (_) {
      return false;
    }
  }

  void releaseSubscription({
    required bool shouldUnsubscribe,
    String? serviceUuid,
    String? characteristicUuid,
  }) {
    final key = subscriptionKey;
    if (key == null) return;

    final targetServiceUuid = serviceUuid ?? subscribedServiceUuid;
    final targetCharacteristicUuid =
        characteristicUuid ?? subscribedCharacteristicUuid;
    final canUnsubscribe =
        shouldUnsubscribe &&
        targetServiceUuid != null &&
        targetCharacteristicUuid != null &&
        isStillConnected();

    registry.releaseAndUnsubscribeIfUnowned(
      key: key,
      token: token,
      shouldCallUnsubscribe: canUnsubscribe,
      performUnsubscribe: () => bleService.unsubscribeCharacteristic(
        connectedDeviceId,
        targetServiceUuid!,
        targetCharacteristicUuid!,
        timeout: timeouts.gattOperation,
      ),
    );
  }

  ref.onDispose(() {
    isDisposed = true;
    unawaited(valueSubscription?.cancel());
    final wasSubscribed = isSubscribed;
    isSubscribed = false;
    releaseSubscription(shouldUnsubscribe: wasSubscribed);
    if (!controller.isClosed) {
      unawaited(controller.close());
    }
  });

  Future<void> start() async {
    try {
      final services = await bleService.discoverServices(
        connectedDeviceId,
        timeout: timeouts.discoverServices,
      );
      if (isDisposed || controller.isClosed) return;

      final batteryService = _findService(
        services,
        BleStandardUuids.batteryService,
      );
      if (batteryService == null) {
        controller.add(null);
        await controller.close();
        return;
      }

      final batteryCharacteristic = _findCharacteristic(
        batteryService,
        BleStandardUuids.batteryLevel,
      );
      if (batteryCharacteristic == null) {
        controller.add(null);
        await controller.close();
        return;
      }

      final properties = batteryCharacteristic.properties;
      final canRead = properties.contains(BleCharacteristicProperty.read);
      final canNotify = properties.contains(BleCharacteristicProperty.notify);
      final canIndicate = properties.contains(
        BleCharacteristicProperty.indicate,
      );

      if (!canRead && !canNotify && !canIndicate) {
        controller.add(null);
        await controller.close();
        return;
      }

      if (canRead) {
        final rawValue = await bleService.readCharacteristic(
          connectedDeviceId,
          batteryService.uuid,
          batteryCharacteristic.uuid,
          timeout: timeouts.gattOperation,
        );
        if (isDisposed || controller.isClosed) return;
        controller.add(decodeBleBatteryLevel(rawValue));
      }

      if (!canNotify && !canIndicate) {
        await controller.close();
        return;
      }

      final key = registry.keyOf(
        connectedDeviceId,
        batteryService.uuid,
        batteryCharacteristic.uuid,
      );
      subscriptionKey = key;
      subscribedServiceUuid = batteryService.uuid;
      subscribedCharacteristicUuid = batteryCharacteristic.uuid;

      await registry.acquireAndWaitForCleanup(key: key, token: token);
      if (isDisposed ||
          controller.isClosed ||
          !registry.isCurrentOwner(key: key, token: token)) {
        return;
      }

      valueSubscription = bleService
          .characteristicValueStream(
            connectedDeviceId,
            batteryCharacteristic.uuid,
            serviceUuid: batteryService.uuid,
          )
          .listen(
            (rawValue) {
              if (isDisposed || controller.isClosed) return;
              controller.add(decodeBleBatteryLevel(rawValue));
            },
            onError: (Object error, StackTrace stackTrace) {
              if (isDisposed || controller.isClosed) return;
              final wasSubscribed = isSubscribed;
              isSubscribed = false;
              releaseSubscription(
                shouldUnsubscribe: wasSubscribed,
                serviceUuid: batteryService.uuid,
                characteristicUuid: batteryCharacteristic.uuid,
              );
              controller.addError(error, stackTrace);
              unawaited(valueSubscription?.cancel());
              unawaited(controller.close());
            },
          );

      if (canNotify) {
        await bleService.subscribeNotifications(
          connectedDeviceId,
          batteryService.uuid,
          batteryCharacteristic.uuid,
          timeout: timeouts.gattOperation,
        );
      } else {
        await bleService.subscribeIndications(
          connectedDeviceId,
          batteryService.uuid,
          batteryCharacteristic.uuid,
          timeout: timeouts.gattOperation,
        );
      }

      if (isDisposed ||
          controller.isClosed ||
          !registry.isCurrentOwner(key: key, token: token)) {
        unawaited(valueSubscription?.cancel());
        releaseSubscription(
          shouldUnsubscribe: true,
          serviceUuid: batteryService.uuid,
          characteristicUuid: batteryCharacteristic.uuid,
        );
        return;
      }

      isSubscribed = true;
    } on Object catch (error, stackTrace) {
      if (isDisposed || controller.isClosed) return;
      unawaited(valueSubscription?.cancel());
      releaseSubscription(shouldUnsubscribe: false);
      controller.addError(error, stackTrace);
      await controller.close();
    }
  }

  unawaited(start());
  return controller.stream;
}

BleGattService? _findService(List<BleGattService> services, String targetUuid) {
  for (final service in services) {
    if (BleStandardUuids.isSameUuid(service.uuid, targetUuid)) {
      return service;
    }
  }
  return null;
}

BleGattCharacteristic? _findCharacteristic(
  BleGattService service,
  String targetUuid,
) {
  for (final characteristic in service.characteristics) {
    if (BleStandardUuids.isSameUuid(characteristic.uuid, targetUuid)) {
      return characteristic;
    }
  }
  return null;
}
