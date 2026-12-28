import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ble_availability_provider.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

@Riverpod(keepAlive: true, retry: _noRetry)
Stream<BleAvailabilityState> bleAvailability(Ref ref) {
  final bleService = ref.watch(bleServiceProvider);
  final timeouts = ref.watch(bleTimeoutsProvider);

  final controller = StreamController<BleAvailabilityState>();
  var isDisposed = false;
  var initialResolved = false;
  var hasStreamEvent = false;
  final bufferedEvents = <BleAvailabilityState>[];

  late final StreamSubscription<BleAvailabilityState> subscription;
  subscription = bleService.availabilityStream.listen(
    (state) {
      if (isDisposed || controller.isClosed) return;
      hasStreamEvent = true;
      if (!initialResolved) {
        bufferedEvents.add(state);
      } else {
        controller.add(state);
      }
    },
    onError: (Object error, StackTrace stackTrace) {
      if (isDisposed || controller.isClosed) return;
      if (initialResolved) {
        controller.addError(error, stackTrace);
      }
    },
  );

  ref.onDispose(() {
    isDisposed = true;
    unawaited(subscription.cancel());
    if (!controller.isClosed) {
      unawaited(controller.close());
    }
  });

  unawaited(
    bleService
        .getAvailabilityState(timeout: timeouts.statusCheck)
        .then(
          (initialState) {
            if (isDisposed || controller.isClosed) return;
            initialResolved = true;
            if (hasStreamEvent) {
              for (final event in bufferedEvents) {
                if (isDisposed || controller.isClosed) return;
                controller.add(event);
              }
              bufferedEvents.clear();
            } else {
              controller.add(initialState);
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (isDisposed || controller.isClosed) return;
            initialResolved = true;
            bufferedEvents.clear();
            unawaited(subscription.cancel());
            controller.addError(error, stackTrace);
            unawaited(controller.close());
          },
        ),
  );

  return controller.stream;
}
