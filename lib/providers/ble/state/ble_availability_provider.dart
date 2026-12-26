import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:universal_ble/universal_ble.dart' show AvailabilityState;

part 'ble_availability_provider.g.dart';

@riverpod
Stream<AvailabilityState> bleAvailability(Ref ref) async* {
  final bleService = ref.watch(bleServiceProvider);
  yield await bleService.getAvailabilityState();
  yield* bleService.availabilityStream;
}
