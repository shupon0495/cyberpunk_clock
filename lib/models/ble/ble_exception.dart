import 'package:flutter/foundation.dart';

@immutable
class BleException implements Exception {
  const new({required this.code, this.message = ''});

  final String code;
  final String message;

  String get displayMessage => message.isNotEmpty ? message : code;

  @override
  String toString() => message.isNotEmpty
      ? 'BleException($code): $message'
      : 'BleException($code)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleException &&
        other.code == code &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(code, message);
}
