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
          AsyncValue<AvailabilityState>,
          AvailabilityState,
          Stream<AvailabilityState>
        >
    with
        $FutureModifier<AvailabilityState>,
        $StreamProvider<AvailabilityState> {
  BleAvailabilityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bleAvailabilityProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleAvailabilityHash();

  @$internal
  @override
  $StreamProviderElement<AvailabilityState> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<AvailabilityState> create(Ref ref) {
    return bleAvailability(ref);
  }
}

String _$bleAvailabilityHash() => r'122ddfbb6c0aaeef555a92853f36170791ec7d8a';
