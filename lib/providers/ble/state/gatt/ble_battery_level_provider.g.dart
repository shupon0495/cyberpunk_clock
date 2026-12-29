// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ble_battery_level_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(bleBatteryLevel)
final bleBatteryLevelProvider = BleBatteryLevelProvider._();

final class BleBatteryLevelProvider
    extends $FunctionalProvider<AsyncValue<int?>, int?, Stream<int?>>
    with $FutureModifier<int?>, $StreamProvider<int?> {
  BleBatteryLevelProvider._()
    : super(
        from: null,
        argument: null,
        retry: _noRetry,
        name: r'bleBatteryLevelProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleBatteryLevelHash();

  @$internal
  @override
  $StreamProviderElement<int?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<int?> create(Ref ref) {
    return bleBatteryLevel(ref);
  }
}

String _$bleBatteryLevelHash() => r'9eb856a5301d225f86dfab6591d2f871bdb42349';
