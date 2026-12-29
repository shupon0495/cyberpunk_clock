// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ble_device_info_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(bleDeviceInfo)
final bleDeviceInfoProvider = BleDeviceInfoProvider._();

final class BleDeviceInfoProvider
    extends
        $FunctionalProvider<
          AsyncValue<BleDeviceInfo?>,
          BleDeviceInfo?,
          FutureOr<BleDeviceInfo?>
        >
    with $FutureModifier<BleDeviceInfo?>, $FutureProvider<BleDeviceInfo?> {
  BleDeviceInfoProvider._()
    : super(
        from: null,
        argument: null,
        retry: _noRetry,
        name: r'bleDeviceInfoProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bleDeviceInfoHash();

  @$internal
  @override
  $FutureProviderElement<BleDeviceInfo?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<BleDeviceInfo?> create(Ref ref) {
    return bleDeviceInfo(ref);
  }
}

String _$bleDeviceInfoHash() => r'590855fe683940c83f10b71ce3769f0923280eab';
