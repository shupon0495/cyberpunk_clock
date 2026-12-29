import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_timeouts.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_availability_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_ble_service.dart';

void main() {
  late FakeBleService fakeService;
  late ProviderContainer container;

  const shortTimeouts = BleTimeouts(
    startScan: Duration(milliseconds: 60),
    stopScan: Duration(milliseconds: 60),
    scanDuration: Duration(milliseconds: 120),
    connect: Duration(milliseconds: 60),
    disconnect: Duration(milliseconds: 60),
    statusCheck: Duration(milliseconds: 40),
  );

  setUp(() {
    fakeService = FakeBleService(
      initialAvailability: BleAvailabilityState.poweredOff,
    );
    container = ProviderContainer(
      overrides: [
        bleServiceProvider.overrideWithValue(fakeService),
        bleTimeoutsProvider.overrideWithValue(shortTimeouts),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await fakeService.dispose();
  });

  test(
    'emits initial availability state first with statusCheck timeout',
    () async {
      final subscription = container.listen(bleAvailabilityProvider, (_, _) {});
      addTearDown(subscription.close);

      final first = await container.read(bleAvailabilityProvider.future);
      expect(first, BleAvailabilityState.poweredOff);
      expect(fakeService.lastAvailabilityTimeout, shortTimeouts.statusCheck);
    },
  );

  test('reflects subsequent availability stream updates', () async {
    final emitted = <BleAvailabilityState>[];
    final subscription = container.listen(bleAvailabilityProvider, (_, next) {
      final value = next.value;
      if (value != null) {
        emitted.add(value);
      }
    }, fireImmediately: true);
    addTearDown(subscription.close);

    await container.read(bleAvailabilityProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(emitted, [BleAvailabilityState.poweredOff]);

    fakeService.emitAvailability(BleAvailabilityState.poweredOn);
    await Future<void>.delayed(Duration.zero);

    expect(emitted, [
      BleAvailabilityState.poweredOff,
      BleAvailabilityState.poweredOn,
    ]);
  });

  test(
    'emits AsyncError with operationTimeout when initial fetch times out and '
    'recovers after invalidate',
    () async {
      final hungCompleter = Completer<void>();
      fakeService.getAvailabilityStateCompleter = hungCompleter;

      final subscription = container.listen(bleAvailabilityProvider, (_, _) {});
      addTearDown(subscription.close);

      await expectLater(
        container.read(bleAvailabilityProvider.future),
        throwsA(
          isA<BleException>().having(
            (e) => e.code,
            'code',
            BleErrorCode.operationTimeout,
          ),
        ),
      );

      final errorState = container.read(bleAvailabilityProvider);
      expect(errorState.hasError, isTrue);
      expect(
        errorState.error,
        isA<BleException>().having(
          (e) => e.code,
          'code',
          BleErrorCode.operationTimeout,
        ),
      );

      // Invalidate to retry initial fetch and resume stream subscription.
      fakeService
        ..getAvailabilityStateCompleter = null
        ..initialAvailability = BleAvailabilityState.poweredOn;
      container.invalidate(bleAvailabilityProvider);

      final retried = await container.read(bleAvailabilityProvider.future);
      expect(retried, BleAvailabilityState.poweredOn);
      await Future<void>.delayed(Duration.zero);

      fakeService.emitAvailability(BleAvailabilityState.poweredOff);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(bleAvailabilityProvider).value,
        BleAvailabilityState.poweredOff,
      );
    },
  );

  test('keeps availability state alive when listeners are removed', () async {
    final firstSub = container.listen(bleAvailabilityProvider, (_, _) {});
    await container.read(bleAvailabilityProvider.future);
    firstSub.close();

    await Future<void>.delayed(Duration.zero);
    expect(fakeService.getAvailabilityStateCallCount, 1);

    // Re-attaching a listener must reuse the kept-alive provider without
    // re-running initial getAvailabilityState().
    final secondSub = container.listen(bleAvailabilityProvider, (_, _) {});
    addTearDown(secondSub.close);

    expect(
      container.read(bleAvailabilityProvider).value,
      BleAvailabilityState.poweredOff,
    );
    expect(fakeService.getAvailabilityStateCallCount, 1);

    fakeService.emitAvailability(BleAvailabilityState.poweredOn);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(bleAvailabilityProvider).value,
      BleAvailabilityState.poweredOn,
    );
    expect(fakeService.getAvailabilityStateCallCount, 1);
  });

  test(
    'prioritizes stream events received while initial getAvailabilityState is '
    'in flight',
    () async {
      final initialCompleter = Completer<void>();
      fakeService
        ..initialAvailability = BleAvailabilityState.poweredOff
        ..getAvailabilityStateCompleter = initialCompleter;

      final emitted = <BleAvailabilityState>[];
      final subscription = container.listen(bleAvailabilityProvider, (_, next) {
        final value = next.value;
        if (value != null) {
          emitted.add(value);
        }
      });
      addTearDown(subscription.close);

      // Stream event arrives before initial getAvailabilityState resolves.
      fakeService.emitAvailability(BleAvailabilityState.poweredOn);
      await Future<void>.delayed(Duration.zero);

      initialCompleter.complete();
      final resolved = await container.read(bleAvailabilityProvider.future);
      await Future<void>.delayed(Duration.zero);

      expect(resolved, BleAvailabilityState.poweredOn);
      expect(emitted, [BleAvailabilityState.poweredOn]);
    },
  );
}
