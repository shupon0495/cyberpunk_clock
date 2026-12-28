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
  // _enqueueUpdateで使用し、初期状態で完了した札があるようにする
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

  // 実際に来た変更の依頼を処理する場所
  // 複数の変更が来た場合には順番待ちをさせる
  Future<AppearanceUpdateResult> _enqueueUpdate({
    required Future<void> Function(AppearanceRepository repository) persist,
    required Appearance Function(Appearance current) nextState,
  }) async {
    final previous = _pendingOperation; // 前の処理の完了を受け取るための札
    final completer = Completer<void>(); // Completerは終了時点を決められるFutureのこと
    _pendingOperation = completer.future; // 自分の存在を札にして、置いておく

    try {
      await previous;
      // 最初にThemeControllerが破棄されていないかを確認する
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

      // 終了時にもThemeControllerが存在しているかを確認する
      if (!ref.mounted) {
        return const AppearanceUpdateResult.failure(
          AppearanceException(
            code: AppearanceErrorCode.unknown,
            message: 'ThemeController has already been disposed.',
          ),
        );
      }

      // 実際にここでproviderの状態を変える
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
