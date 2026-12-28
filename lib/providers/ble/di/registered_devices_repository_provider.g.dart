// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'registered_devices_repository_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(registeredDevicesRepository)
final registeredDevicesRepositoryProvider =
    RegisteredDevicesRepositoryProvider._();

final class RegisteredDevicesRepositoryProvider
    extends
        $FunctionalProvider<
          RegisteredDevicesRepository,
          RegisteredDevicesRepository,
          RegisteredDevicesRepository
        >
    with $Provider<RegisteredDevicesRepository> {
  RegisteredDevicesRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'registeredDevicesRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$registeredDevicesRepositoryHash();

  @$internal
  @override
  $ProviderElement<RegisteredDevicesRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  RegisteredDevicesRepository create(Ref ref) {
    return registeredDevicesRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RegisteredDevicesRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RegisteredDevicesRepository>(value),
    );
  }
}

String _$registeredDevicesRepositoryHash() =>
    r'a8a8b368091aee552dacd4b7fed73cc70983e86b';
