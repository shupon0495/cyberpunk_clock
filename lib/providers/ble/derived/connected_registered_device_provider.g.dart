// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connected_registered_device_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(connectedRegisteredDevice)
final connectedRegisteredDeviceProvider = ConnectedRegisteredDeviceProvider._();

final class ConnectedRegisteredDeviceProvider
    extends
        $FunctionalProvider<
          RegisteredDevice?,
          RegisteredDevice?,
          RegisteredDevice?
        >
    with $Provider<RegisteredDevice?> {
  ConnectedRegisteredDeviceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectedRegisteredDeviceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectedRegisteredDeviceHash();

  @$internal
  @override
  $ProviderElement<RegisteredDevice?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  RegisteredDevice? create(Ref ref) {
    return connectedRegisteredDevice(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RegisteredDevice? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RegisteredDevice?>(value),
    );
  }
}

String _$connectedRegisteredDeviceHash() =>
    r'd6374b50f46dfc6c5a7364774ce1aae2b3102f18';
