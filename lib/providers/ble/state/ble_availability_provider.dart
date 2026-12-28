import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_availability_provider.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

@Riverpod(keepAlive: true, retry: _noRetry)
Stream<BleAvailabilityState> bleAvailability(Ref ref) async* {
  final bleService = ref.watch(bleServiceProvider);
  final timeouts = ref.watch(bleTimeoutsProvider);
  yield await bleService.getAvailabilityState(timeout: timeouts.statusCheck);
  yield* bleService.availabilityStream;
}
