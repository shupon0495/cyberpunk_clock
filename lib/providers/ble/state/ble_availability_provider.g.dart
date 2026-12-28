// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ble_availability_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(bleAvailability)
final bleAvailabilityProvider = BleAvailabilityProvider._();

final class BleAvailabilityProvider
    extends
        $FunctionalProvider<
          AsyncValue<BleAvailabilityState>,
          BleAvailabilityState,
          Stream<BleAvailabilityState>
        >
    with
        $FutureModifier<BleAvailabilityState>,
        $StreamProvider<BleAvailabilityState> {
  BleAvailabilityProvider._()
    : super(
        from: null,
        argument: null,
        retry: _noRetry,
        name: r'bleAvailabilityProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleAvailabilityHash();

  @$internal
  @override
  $StreamProviderElement<BleAvailabilityState> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<BleAvailabilityState> create(Ref ref) {
    return bleAvailability(ref);
  }
}

String _$bleAvailabilityHash() => r'2ba5d2e018c455d8e049d6d8047792b3c3f985e5';
