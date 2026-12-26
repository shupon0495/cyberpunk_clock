// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ble_connection_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(BleConnection)
final bleConnectionProvider = BleConnectionProvider._();

final class BleConnectionProvider
    extends $NotifierProvider<BleConnection, BleConnectionState> {
  BleConnectionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bleConnectionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleConnectionHash();

  @$internal
  @override
  BleConnection create() => BleConnection();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BleConnectionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BleConnectionState>(value),
    );
  }
}

String _$bleConnectionHash() => r'94109fbb09274c9bbc210d1651e34e18fd9ef758';

abstract class _$BleConnection extends $Notifier<BleConnectionState> {
  BleConnectionState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<BleConnectionState, BleConnectionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<BleConnectionState, BleConnectionState>,
              BleConnectionState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
