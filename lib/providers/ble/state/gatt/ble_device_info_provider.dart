import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:cyberpunk_clock/models/ble/ble_device_info.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_standard_uuids.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_device_info_provider.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

bool _isFatalConnectionError(BleErrorCode code) {
  return switch (code) {
    BleErrorCode.deviceDisconnected ||
    BleErrorCode.bluetoothUnavailable ||
    BleErrorCode.permissionDenied => true,
    _ => false,
  };
}

@Riverpod(retry: _noRetry)
Future<BleDeviceInfo?> bleDeviceInfo(Ref ref) async {
  final connectedDeviceId = ref.watch(
    bleControllerProvider.select(
      (state) => state.phase == BlePhase.connected ? state.deviceId : null,
    ),
  );
  if (connectedDeviceId == null || connectedDeviceId.trim().isEmpty) {
    return null;
  }

  final bleService = ref.watch(bleServiceProvider);
  final timeouts = ref.watch(bleTimeoutsProvider);

  var isDisposed = false;
  ref.onDispose(() {
    isDisposed = true;
  });

  final services = await bleService.discoverServices(
    connectedDeviceId,
    timeout: timeouts.discoverServices,
  );
  if (isDisposed) return null;

  final disService = _findService(
    services,
    BleStandardUuids.deviceInformationService,
  );
  if (disService == null) {
    return null;
  }

  Future<String?> readStringCharacteristic(String targetUuid) async {
    if (isDisposed) return null;
    final characteristic = _findCharacteristic(disService, targetUuid);
    if (characteristic == null ||
        !characteristic.properties.contains(BleCharacteristicProperty.read)) {
      return null;
    }

    try {
      final rawValue = await bleService.readCharacteristic(
        connectedDeviceId,
        disService.uuid,
        characteristic.uuid,
        timeout: timeouts.gattOperation,
      );
      if (isDisposed) return null;
      return decodeBleUtf8String(rawValue);
    } on BleException catch (error) {
      if (_isFatalConnectionError(error.code)) {
        rethrow;
      }
      return null;
    }
  }

  final manufacturerName = await readStringCharacteristic(
    BleStandardUuids.manufacturerName,
  );
  if (isDisposed) return null;
  final modelNumber = await readStringCharacteristic(
    BleStandardUuids.modelNumber,
  );
  if (isDisposed) return null;
  final serialNumber = await readStringCharacteristic(
    BleStandardUuids.serialNumber,
  );
  if (isDisposed) return null;
  final hardwareRevision = await readStringCharacteristic(
    BleStandardUuids.hardwareRevision,
  );
  if (isDisposed) return null;
  final firmwareRevision = await readStringCharacteristic(
    BleStandardUuids.firmwareRevision,
  );
  if (isDisposed) return null;
  final softwareRevision = await readStringCharacteristic(
    BleStandardUuids.softwareRevision,
  );
  if (isDisposed) return null;

  return BleDeviceInfo(
    manufacturerName: manufacturerName,
    modelNumber: modelNumber,
    serialNumber: serialNumber,
    hardwareRevision: hardwareRevision,
    firmwareRevision: firmwareRevision,
    softwareRevision: softwareRevision,
  );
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
