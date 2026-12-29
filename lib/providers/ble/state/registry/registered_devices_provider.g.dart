// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'registered_devices_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(RegisteredDevicesController)
final registeredDevicesControllerProvider =
    RegisteredDevicesControllerProvider._();

final class RegisteredDevicesControllerProvider
    extends
        $AsyncNotifierProvider<
          RegisteredDevicesController,
          List<RegisteredDevice>
        > {
  RegisteredDevicesControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'registeredDevicesControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$registeredDevicesControllerHash();

  @$internal
  @override
  RegisteredDevicesController create() => RegisteredDevicesController();
}

String _$registeredDevicesControllerHash() =>
    r'841a0f6c50216b8bb6ad9f6fb7ce0d1a5d14d5ea';

abstract class _$RegisteredDevicesController
    extends $AsyncNotifier<List<RegisteredDevice>> {
  FutureOr<List<RegisteredDevice>> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<List<RegisteredDevice>>, List<RegisteredDevice>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<List<RegisteredDevice>>,
                List<RegisteredDevice>
              >,
              AsyncValue<List<RegisteredDevice>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
