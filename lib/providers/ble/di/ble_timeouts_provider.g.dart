// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ble_timeouts_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(bleTimeouts)
final bleTimeoutsProvider = BleTimeoutsProvider._();

final class BleTimeoutsProvider
    extends $FunctionalProvider<BleTimeouts, BleTimeouts, BleTimeouts>
    with $Provider<BleTimeouts> {
  BleTimeoutsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bleTimeoutsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleTimeoutsHash();

  @$internal
  @override
  $ProviderElement<BleTimeouts> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BleTimeouts create(Ref ref) {
    return bleTimeouts(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BleTimeouts value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BleTimeouts>(value),
    );
  }
}

String _$bleTimeoutsHash() => r'e69eb2f0b2935cf2ce6eae8c6afc8dfb41796c9a';
