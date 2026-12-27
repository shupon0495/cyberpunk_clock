import 'package:flutter/foundation.dart';

@immutable
class BleTimeouts {
  const new({
    this.startScan = const Duration(seconds: 5),
    this.stopScan = const Duration(seconds: 5),
    this.scanDuration = const Duration(seconds: 30),
    this.connect = const Duration(seconds: 10),
    this.disconnect = const Duration(seconds: 5),
    this.statusCheck = const Duration(seconds: 3),
  });

  final Duration startScan;
  final Duration stopScan;
  final Duration scanDuration;
  final Duration connect;
  final Duration disconnect;
  final Duration statusCheck;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleTimeouts &&
        other.startScan == startScan &&
        other.stopScan == stopScan &&
        other.scanDuration == scanDuration &&
        other.connect == connect &&
        other.disconnect == disconnect &&
        other.statusCheck == statusCheck;
  }

  @override
  int get hashCode => Object.hash(
    startScan,
    stopScan,
    scanDuration,
    connect,
    disconnect,
    statusCheck,
  );
}
