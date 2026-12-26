// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ble_scan_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(BleScan)
final bleScanProvider = BleScanProvider._();

final class BleScanProvider extends $NotifierProvider<BleScan, BleScanState> {
  BleScanProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bleScanProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleScanHash();

  @$internal
  @override
  BleScan create() => BleScan();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BleScanState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BleScanState>(value),
    );
  }
}

String _$bleScanHash() => r'03652bbfb8b5a5ea551925a6d4ad23d2aaee7d84';

abstract class _$BleScan extends $Notifier<BleScanState> {
  BleScanState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<BleScanState, BleScanState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<BleScanState, BleScanState>,
              BleScanState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
