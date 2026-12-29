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

String _$bleAvailabilityHash() => r'db62f5f3c4fef503de3ffaa687f19c948c29e3d6';
