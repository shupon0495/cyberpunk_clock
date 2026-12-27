import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_availability_provider.g.dart';

@riverpod
Stream<BleAvailabilityState> bleAvailability(Ref ref) async* {
  final bleService = ref.watch(bleServiceProvider);
  yield await bleService.getAvailabilityState();
  yield* bleService.availabilityStream;
}
