import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/ble_availability_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_ble/universal_ble.dart' show AvailabilityState;

import '../../helpers/fake_ble_service.dart';

void main() {
  late FakeBleService fakeService;
  late ProviderContainer container;

  setUp(() {
    fakeService = FakeBleService(
      initialAvailability: AvailabilityState.poweredOff,
    );
    container = ProviderContainer(
      overrides: [bleServiceProvider.overrideWithValue(fakeService)],
    );
  });

  tearDown(() async {
    container.dispose();
    await fakeService.dispose();
  });

  test('emits initial availability state first', () async {
    final subscription = container.listen(bleAvailabilityProvider, (_, _) {});
    addTearDown(subscription.close);

    final first = await container.read(bleAvailabilityProvider.future);
    expect(first, AvailabilityState.poweredOff);
  });

  test('reflects subsequent availability stream updates', () async {
    final emitted = <AvailabilityState>[];
    final subscription = container.listen(bleAvailabilityProvider, (_, next) {
      final value = next.value;
      if (value != null) {
        emitted.add(value);
      }
    }, fireImmediately: true);
    addTearDown(subscription.close);

    await container.read(bleAvailabilityProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(emitted, [AvailabilityState.poweredOff]);

    fakeService.emitAvailability(AvailabilityState.poweredOn);
    await Future<void>.delayed(Duration.zero);

    expect(emitted, [
      AvailabilityState.poweredOff,
      AvailabilityState.poweredOn,
    ]);
  });
}
