import 'package:flutter/foundation.dart';

enum RegisteredDeviceErrorCode {
  invalidDeviceId,
  invalidName,
  deviceNotFound,
  persistenceFailed,
  unknown,
}

@immutable
class RegisteredDeviceException implements Exception {
  const new({required this.code, this.message = ''});

  final RegisteredDeviceErrorCode code;
  final String message;

  String get displayMessage => message.isNotEmpty ? message : code.name;

  @override
  String toString() => message.isNotEmpty
      ? 'RegisteredDeviceException(${code.name}): $message'
      : 'RegisteredDeviceException(${code.name})';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RegisteredDeviceException &&
        other.code == code &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(code, message);
}

@immutable
class RegisteredDeviceUpdateResult {
  const new success() : isSuccess = true, error = null;

  const new failure(RegisteredDeviceException this.error) : isSuccess = false;

  final bool isSuccess;
  final RegisteredDeviceException? error;

  @override
  String toString() => isSuccess
      ? 'RegisteredDeviceUpdateResult.success()'
      : 'RegisteredDeviceUpdateResult.failure($error)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RegisteredDeviceUpdateResult &&
        other.isSuccess == isSuccess &&
        other.error == error;
  }

  @override
  int get hashCode => Object.hash(isSuccess, error);
}

@immutable
class RegisteredDevice {
  factory({required String deviceId, required String name}) {
    final normalizedDeviceId = normalizeDeviceId(deviceId);
    if (normalizedDeviceId.isEmpty) {
      throw const RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.invalidDeviceId,
        message: 'Device ID must not be empty.',
      );
    }

    final normalizedName = normalizeName(name);
    if (normalizedName.isEmpty) {
      throw const RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.invalidName,
        message: 'Device name must not be empty.',
      );
    }

    return RegisteredDevice._(
      deviceId: normalizedDeviceId,
      name: normalizedName,
    );
  }

  const new _({required this.deviceId, required this.name});

  factory fromJson(Map<String, dynamic> json) {
    final rawDeviceId = json['deviceId'];
    if (rawDeviceId is! String) {
      throw const RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.invalidDeviceId,
        message: 'deviceId must be a String.',
      );
    }

    final rawName = json['name'];
    if (rawName is! String) {
      throw const RegisteredDeviceException(
        code: RegisteredDeviceErrorCode.invalidName,
        message: 'name must be a String.',
      );
    }

    return RegisteredDevice(deviceId: rawDeviceId, name: rawName);
  }

  final String deviceId;
  final String name;

  static String normalizeDeviceId(String deviceId) =>
      deviceId.trim().toLowerCase();

  static String normalizeName(String name) => name.trim();

  static RegisteredDevice? tryFromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }

    final rawDeviceId = raw['deviceId'];
    final rawName = raw['name'];
    if (rawDeviceId is! String || rawName is! String) {
      return null;
    }

    final normalizedDeviceId = normalizeDeviceId(rawDeviceId);
    final normalizedName = normalizeName(rawName);
    if (normalizedDeviceId.isEmpty || normalizedName.isEmpty) {
      return null;
    }

    return RegisteredDevice._(
      deviceId: normalizedDeviceId,
      name: normalizedName,
    );
  }

  RegisteredDevice copyWith({String? deviceId, String? name}) {
    return RegisteredDevice(
      deviceId: deviceId ?? this.deviceId,
      name: name ?? this.name,
    );
  }

  Map<String, Object?> toJson() => {'deviceId': deviceId, 'name': name};

  @override
  String toString() => 'RegisteredDevice(deviceId: $deviceId, name: $name)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RegisteredDevice &&
        other.deviceId == deviceId &&
        other.name == name;
  }

  @override
  int get hashCode => Object.hash(deviceId, name);
}
