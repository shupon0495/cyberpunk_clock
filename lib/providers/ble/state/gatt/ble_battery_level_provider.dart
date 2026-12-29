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

  final controller = StreamController<int?>();
  var isDisposed = false;
  var isSubscribed = false;
  StreamSubscription<Uint8List>? valueSubscription;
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

  void unsubscribeIfConnected(String serviceUuid, String characteristicUuid) {
    if (!isStillConnected()) return;
    unawaited(
      bleService
          .unsubscribeCharacteristic(
            connectedDeviceId,
            serviceUuid,
            characteristicUuid,
            timeout: timeouts.gattOperation,
          )
          .catchError((Object _) {}),
    );
  }

  ref.onDispose(() {
    isDisposed = true;
    unawaited(valueSubscription?.cancel());
    if (isSubscribed &&
        subscribedServiceUuid != null &&
        subscribedCharacteristicUuid != null) {
      unsubscribeIfConnected(
        subscribedServiceUuid!,
        subscribedCharacteristicUuid!,
      );
    }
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
              if (isSubscribed) {
                isSubscribed = false;
                unsubscribeIfConnected(
                  batteryService.uuid,
                  batteryCharacteristic.uuid,
                );
              }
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

      if (isDisposed || controller.isClosed) {
        unsubscribeIfConnected(batteryService.uuid, batteryCharacteristic.uuid);
        return;
      }

      subscribedServiceUuid = batteryService.uuid;
      subscribedCharacteristicUuid = batteryCharacteristic.uuid;
      isSubscribed = true;
    } on Object catch (error, stackTrace) {
      if (isDisposed || controller.isClosed) return;
      unawaited(valueSubscription?.cancel());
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
