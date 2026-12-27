// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ble_controller_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(BleController)
final bleControllerProvider = BleControllerProvider._();

final class BleControllerProvider
    extends $NotifierProvider<BleController, BleControllerState> {
  BleControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bleControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleControllerHash();

  @$internal
  @override
  BleController create() => BleController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BleControllerState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BleControllerState>(value),
    );
  }
}

String _$bleControllerHash() => r'99e0a11fc9b020303d2bb47c246f5339096e8ae1';

abstract class _$BleController extends $Notifier<BleControllerState> {
  BleControllerState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<BleControllerState, BleControllerState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<BleControllerState, BleControllerState>,
              BleControllerState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
