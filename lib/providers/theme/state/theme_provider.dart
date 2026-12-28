import 'dart:async';

import 'package:cyberpunk_clock/models/theme/appearance.dart';
import 'package:cyberpunk_clock/providers/theme/di/appearance_repository_provider.dart';
import 'package:cyberpunk_clock/repositories/theme/appearance_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'theme_provider.g.dart';

@Riverpod(keepAlive: true)
// テーマに関する変更を受け付ける窓口
class ThemeController extends _$ThemeController {
  Future<void> _pendingOperation = Future<void>.value();

  @override
  FutureOr<Appearance> build() {
    final repository = ref.watch(appearanceRepositoryProvider);
    return repository.load();
  }

  Future<AppearanceUpdateResult> setMode(ThemeMode mode) => _enqueueUpdate(
    persist: (repository) => repository.saveMode(mode),
    nextState: (current) => current.copyWith(mode: mode),
  );

  Future<AppearanceUpdateResult> setColor(Color color) {
    final normalized = Appearance.normalizeColor(color);
    return _enqueueUpdate(
      persist: (repository) => repository.saveColor(normalized),
      nextState: (current) => current.copyWith(color: normalized),
    );
  }

  Future<AppearanceUpdateResult> setFont(AppearanceFont font) => _enqueueUpdate(
    persist: (repository) => repository.saveFont(font),
    nextState: (current) => current.copyWith(font: font),
  );

  Future<AppearanceUpdateResult> reset() => _enqueueUpdate(
    persist: (repository) => repository.reset(),
    nextState: (_) => const Appearance(),
  );

  Future<AppearanceUpdateResult> _enqueueUpdate({
    required Future<void> Function(AppearanceRepository repository) persist,
    required Appearance Function(Appearance current) nextState,
  }) async {
    final previous = _pendingOperation;
    final completer = Completer<void>();
    _pendingOperation = completer.future;

    try {
      await previous;
      if (!ref.mounted) {
        return const AppearanceUpdateResult.failure(
          AppearanceException(
            code: AppearanceErrorCode.unknown,
            message: 'ThemeController has already been disposed.',
          ),
        );
      }

      final repository = ref.read(appearanceRepositoryProvider);
      final current = state.asData?.value ?? repository.load();
      await persist(repository);

      if (!ref.mounted) {
        return const AppearanceUpdateResult.failure(
          AppearanceException(
            code: AppearanceErrorCode.unknown,
            message: 'ThemeController has already been disposed.',
          ),
        );
      }

      state = AsyncData(nextState(current));
      return const AppearanceUpdateResult.success();
    } on AppearanceException catch (error) {
      return AppearanceUpdateResult.failure(error);
    } on Object catch (error) {
      return AppearanceUpdateResult.failure(
        AppearanceException(
          code: AppearanceErrorCode.unknown,
          message: error.toString(),
        ),
      );
    } finally {
      completer.complete();
    }
  }
}
