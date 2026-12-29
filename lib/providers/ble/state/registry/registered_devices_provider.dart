import 'dart:async';

import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/providers/ble/di/registered_devices_repository_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'registered_devices_provider.g.dart';

@Riverpod(keepAlive: true)
class RegisteredDevicesController extends _$RegisteredDevicesController {
  Future<void> _pendingOperation = Future<void>.value();

  @override
  FutureOr<List<RegisteredDevice>> build() {
    final repository = ref.watch(registeredDevicesRepositoryProvider);
    return List<RegisteredDevice>.unmodifiable(repository.load());
  }

  Future<RegisteredDeviceUpdateResult> register({
    required String deviceId,
    required String name,
  }) => _enqueueUpdate((current) {
    final device = RegisteredDevice(deviceId: deviceId, name: name);
    final next = List<RegisteredDevice>.of(current);
    final index = next.indexWhere(
      (existing) => existing.deviceId == device.deviceId,
    );
    if (index >= 0) {
      next[index] = device;
    } else {
      next.add(device);
    }
    return next;
  });

  Future<RegisteredDeviceUpdateResult> rename(
    String deviceId,
    String newName,
  ) => _enqueueUpdate((current) {
    final normalizedId = RegisteredDevice.normalizeDeviceId(deviceId);
    if (normalizedId.isEmpty) {
      throw const RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.invalidDeviceId,
        message: 'Device ID must not be empty.',
      );
    }

    final normalizedName = RegisteredDevice.normalizeName(newName);
    if (normalizedName.isEmpty) {
      throw const RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.invalidName,
        message: 'Device name must not be empty.',
      );
    }

    final index = current.indexWhere(
      (existing) => existing.deviceId == normalizedId,
    );
    if (index < 0) {
      throw RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.deviceNotFound,
        message: 'Registered device not found: $normalizedId',
      );
    }

    final next = List<RegisteredDevice>.of(current);
    next[index] = next[index].copyWith(name: normalizedName);
    return next;
  });

  Future<RegisteredDeviceUpdateResult> remove(String deviceId) =>
      _enqueueUpdate((current) {
        final normalizedId = RegisteredDevice.normalizeDeviceId(deviceId);
        if (normalizedId.isEmpty) {
          throw const RegisteredDeviceException(
            code: RegisteredDeviceErrorCode.invalidDeviceId,
            message: 'Device ID must not be empty.',
          );
        }

        final index = current.indexWhere(
          (existing) => existing.deviceId == normalizedId,
        );
        if (index < 0) {
          return null;
        }

        final next = List<RegisteredDevice>.of(current)..removeAt(index);
        return next;
      });

  Future<RegisteredDeviceUpdateResult> _enqueueUpdate(
    List<RegisteredDevice>? Function(List<RegisteredDevice> current) transform,
  ) async {
    final previous = _pendingOperation;
    final completer = Completer<void>();
    _pendingOperation = completer.future;

    try {
      await previous;
      if (!ref.mounted) {
        return const RegisteredDeviceUpdateResult.failure(
          RegisteredDeviceException(
            code: RegisteredDeviceErrorCode.unknown,
            message: 'RegisteredDevicesController has already been disposed.',
          ),
        );
      }

      final repository = ref.read(registeredDevicesRepositoryProvider);
      final current = state.asData?.value ?? repository.load();
      final next = transform(current);
      if (next == null) {
        return const RegisteredDeviceUpdateResult.success();
      }

      final immutableNext = List<RegisteredDevice>.unmodifiable(next);
      await repository.save(immutableNext);

      if (!ref.mounted) {
        return const RegisteredDeviceUpdateResult.failure(
          RegisteredDeviceException(
            code: RegisteredDeviceErrorCode.unknown,
            message: 'RegisteredDevicesController has already been disposed.',
          ),
        );
      }

      state = AsyncData(immutableNext);
      return const RegisteredDeviceUpdateResult.success();
    } on RegisteredDeviceException catch (error) {
      return RegisteredDeviceUpdateResult.failure(error);
    } on Object catch (error) {
      return RegisteredDeviceUpdateResult.failure(
        RegisteredDeviceException(
          code: RegisteredDeviceErrorCode.unknown,
          message: error.toString(),
        ),
      );
    } finally {
      completer.complete();
    }
  }
}
