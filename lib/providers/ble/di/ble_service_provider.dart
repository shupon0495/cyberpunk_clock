import 'package:cyberpunk_clock/services/ble_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_service_provider.g.dart';

@Riverpod(keepAlive: true)
BleService bleService(Ref ref) {
  return const BleService();
}
