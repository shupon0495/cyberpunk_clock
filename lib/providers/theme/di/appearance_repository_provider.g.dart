// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'appearance_repository_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(appearanceRepository)
final appearanceRepositoryProvider = AppearanceRepositoryProvider._();

final class AppearanceRepositoryProvider
    extends
        $FunctionalProvider<
          AppearanceRepository,
          AppearanceRepository,
          AppearanceRepository
        >
    with $Provider<AppearanceRepository> {
  AppearanceRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appearanceRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appearanceRepositoryHash();

  @$internal
  @override
  $ProviderElement<AppearanceRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AppearanceRepository create(Ref ref) {
    return appearanceRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppearanceRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppearanceRepository>(value),
    );
  }
}

String _$appearanceRepositoryHash() =>
    r'6b95255e204d0fee0d8689799e43a85e704d45be';
