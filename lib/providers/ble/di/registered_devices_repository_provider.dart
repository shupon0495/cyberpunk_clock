import 'package:cyberpunk_clock/providers/di/shared_preferences_provider.dart';
import 'package:cyberpunk_clock/repositories/ble/registered_devices_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'registered_devices_repository_provider.g.dart';

@Riverpod(keepAlive: true)
RegisteredDevicesRepository registeredDevicesRepository(Ref ref) {
  final preferences = ref.watch(sharedPreferencesProvider);
  return RegisteredDevicesRepository(preferences);
}
