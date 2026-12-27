import 'package:cyberpunk_clock/models/ble/ble_timeouts.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_timeouts_provider.g.dart';

@Riverpod(keepAlive: true)
BleTimeouts bleTimeouts(Ref ref) {
  return const BleTimeouts();
}
