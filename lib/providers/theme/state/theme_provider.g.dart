// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'theme_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ThemeController)
final themeControllerProvider = ThemeControllerProvider._();

final class ThemeControllerProvider
    extends $AsyncNotifierProvider<ThemeController, Appearance> {
  ThemeControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'themeControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$themeControllerHash();

  @$internal
  @override
  ThemeController create() => ThemeController();
}

String _$themeControllerHash() => r'bc965a567a39bcb2ae359f8f9b70482450208dd7';

abstract class _$ThemeController extends $AsyncNotifier<Appearance> {
  FutureOr<Appearance> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<Appearance>, Appearance>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<Appearance>, Appearance>,
              AsyncValue<Appearance>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
