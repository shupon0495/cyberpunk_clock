import 'dart:async';

import 'package:cyberpunk_clock/models/theme/appearance.dart';
import 'package:cyberpunk_clock/providers/di/shared_preferences_provider.dart';
import 'package:cyberpunk_clock/providers/theme/di/appearance_repository_provider.dart';
import 'package:cyberpunk_clock/providers/theme/state/theme_provider.dart';
import 'package:cyberpunk_clock/repositories/theme/appearance_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAppearanceRepository implements AppearanceRepository {
  new({
    this.initial = const Appearance(),
    this.onSaveMode,
    this.onSaveColor,
    this.onReset,
  });

  Appearance initial;
  Future<void> Function(ThemeMode mode)? onSaveMode;
  Future<void> Function(Color color)? onSaveColor;
  Future<void> Function()? onReset;

  final List<String> log = [];

  @override
  Appearance load() => initial;

  @override
  Future<void> saveMode(ThemeMode mode) async {
    log.add('saveMode:${mode.name}');
    if (onSaveMode != null) {
      await onSaveMode!(mode);
    }
    initial = initial.copyWith(mode: mode);
  }

  @override
  Future<void> saveColor(Color color) async {
    log.add('saveColor:${Appearance.formatHexColor(color)}');
    if (onSaveColor != null) {
      await onSaveColor!(color);
    }
    initial = initial.copyWith(color: color);
  }

  @override
  Future<void> saveFont(AppearanceFont font) async {
    log.add('saveFont:${font.name}');
    initial = initial.copyWith(font: font);
  }

  @override
  Future<void> reset() async {
    log.add('reset');
    if (onReset != null) {
      await onReset!();
    }
    initial = const Appearance();
  }
}

class _PartialFailingSharedPreferences implements SharedPreferences {
  new({required Map<String, Object> initialValues, required this.failRemoveKey})
    : _storage = Map<String, Object>.of(initialValues);

  final Map<String, Object> _storage;
  final String failRemoveKey;

  @override
  Object? get(String key) => _storage[key];

  @override
  Future<bool> setString(String key, String value) async {
    _storage[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    if (key == failRemoveKey) {
      return false;
    }
    _storage.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('sharedPreferencesProvider', () {
    test('throws UnimplementedError when not overridden', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        () => container.read(sharedPreferencesProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => e.exception,
            'exception',
            isA<UnimplementedError>(),
          ),
        ),
      );
    });
  });

  group('ThemeController', () {
    test('loads saved appearance synchronously as AsyncData', () async {
      SharedPreferences.setMockInitialValues({
        AppearanceRepository.modeKey: 'dark',
        AppearanceRepository.colorKey: '#123456',
        AppearanceRepository.fontKey: 'orbitron',
      });
      final preferences = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(container.dispose);

      final state = container.read(themeControllerProvider);
      expect(
        state,
        const AsyncData<Appearance>(
          Appearance(
            mode: ThemeMode.dark,
            color: Color(0xff123456),
            font: AppearanceFont.orbitron,
          ),
        ),
      );
    });

    test(
      'setMode, setColor, setFont, and reset update state and storage',
      () async {
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(themeControllerProvider.notifier);

        expect(
          await notifier.setMode(ThemeMode.dark),
          const AppearanceUpdateResult.success(),
        );
        expect(
          await notifier.setColor(const Color(0xff00aa88)),
          const AppearanceUpdateResult.success(),
        );
        expect(
          await notifier.setFont(AppearanceFont.spaceMono),
          const AppearanceUpdateResult.success(),
        );

        expect(
          container.read(themeControllerProvider),
          const AsyncData<Appearance>(
            Appearance(
              mode: ThemeMode.dark,
              color: Color(0xff00aa88),
              font: AppearanceFont.spaceMono,
            ),
          ),
        );
        expect(preferences.getString(AppearanceRepository.modeKey), 'dark');
        expect(preferences.getString(AppearanceRepository.colorKey), '#00AA88');
        expect(
          preferences.getString(AppearanceRepository.fontKey),
          'spaceMono',
        );

        expect(await notifier.reset(), const AppearanceUpdateResult.success());
        expect(
          container.read(themeControllerProvider),
          const AsyncData<Appearance>(Appearance()),
        );
        expect(preferences.get(AppearanceRepository.modeKey), isNull);
      },
    );

    test(
      'setColor normalizes translucent colors so state matches persisted RGB',
      () async {
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        );
        addTearDown(container.dispose);

        final result = await container
            .read(themeControllerProvider.notifier)
            .setColor(const Color(0x80123456));

        expect(result, const AppearanceUpdateResult.success());
        expect(
          container
              .read(themeControllerProvider)
              .asData
              ?.value
              .color
              .toARGB32(),
          0xff123456,
        );
        expect(preferences.getString(AppearanceRepository.colorKey), '#123456');
        expect(
          container.read(themeControllerProvider).asData?.value,
          AppearanceRepository(preferences).load(),
        );
      },
    );

    test(
      'preserves previous theme and returns failure without throwing on error',
      () async {
        const initial = Appearance(
          mode: ThemeMode.dark,
          color: Color(0xff123456),
          font: AppearanceFont.orbitron,
        );
        final repository = _FakeAppearanceRepository(
          initial: initial,
          onSaveColor: (_) => throw const AppearanceException(
            code: AppearanceErrorCode.persistenceFailed,
            message: 'disk full',
          ),
          onReset: () => throw StateError('unexpected failure'),
        );
        final container = ProviderContainer(
          overrides: [
            appearanceRepositoryProvider.overrideWithValue(repository),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(themeControllerProvider.notifier);

        final colorResult = await notifier.setColor(const Color(0xffff0000));
        expect(colorResult.isSuccess, isFalse);
        expect(colorResult.error?.code, AppearanceErrorCode.persistenceFailed);
        expect(
          container.read(themeControllerProvider),
          const AsyncData<Appearance>(initial),
        );

        final resetResult = await notifier.reset();
        expect(resetResult.isSuccess, isFalse);
        expect(resetResult.error?.code, AppearanceErrorCode.unknown);
        expect(
          container.read(themeControllerProvider),
          const AsyncData<Appearance>(initial),
        );
      },
    );

    test(
      'serializes rapid concurrent updates so final user intent always wins',
      () async {
        final firstSaveCompleter = Completer<void>();
        var colorSaveCount = 0;

        final repository = _FakeAppearanceRepository(
          onSaveColor: (_) async {
            colorSaveCount += 1;
            if (colorSaveCount == 1) {
              await firstSaveCompleter.future;
            }
          },
        );
        final container = ProviderContainer(
          overrides: [
            appearanceRepositoryProvider.overrideWithValue(repository),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(themeControllerProvider.notifier);

        final firstFuture = notifier.setColor(const Color(0xffff0000));
        final secondFuture = notifier.setMode(ThemeMode.dark);
        final thirdFuture = notifier.setColor(const Color(0xff0000ff));

        firstSaveCompleter.complete();
        final results = await Future.wait([
          firstFuture,
          secondFuture,
          thirdFuture,
        ]);

        expect(results.every((r) => r.isSuccess), isTrue);
        expect(repository.log, [
          'saveColor:#FF0000',
          'saveMode:dark',
          'saveColor:#0000FF',
        ]);
        expect(
          container.read(themeControllerProvider),
          const AsyncData<Appearance>(
            Appearance(mode: ThemeMode.dark, color: Color(0xff0000ff)),
          ),
        );
      },
    );

    test('handles disposal during in-flight persistence safely', () async {
      final saveCompleter = Completer<void>();
      final repository = _FakeAppearanceRepository(
        onSaveMode: (_) => saveCompleter.future,
      );
      final container = ProviderContainer(
        overrides: [appearanceRepositoryProvider.overrideWithValue(repository)],
      );

      final notifier = container.read(themeControllerProvider.notifier);
      final future = notifier.setMode(ThemeMode.dark);

      container.dispose();
      saveCompleter.complete();

      final result = await future;
      expect(result.isSuccess, isFalse);
      expect(result.error?.code, AppearanceErrorCode.unknown);
    });

    test(
      'continues queued updates cleanly after a preceding update fails',
      () async {
        final failCompleter = Completer<void>();
        const initial = Appearance(
          mode: ThemeMode.light,
          color: Color(0xff112233),
          font: AppearanceFont.orbitron,
        );
        final repository = _FakeAppearanceRepository(
          initial: initial,
          onSaveColor: (_) async {
            await failCompleter.future;
            throw const AppearanceException(
              code: AppearanceErrorCode.persistenceFailed,
              message: 'color write failed',
            );
          },
        );
        final container = ProviderContainer(
          overrides: [
            appearanceRepositoryProvider.overrideWithValue(repository),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(themeControllerProvider.notifier);
        final failedColorFuture = notifier.setColor(const Color(0xffff0000));
        final succeededModeFuture = notifier.setMode(ThemeMode.dark);

        failCompleter.complete();
        final failedResult = await failedColorFuture;
        final succeededResult = await succeededModeFuture;

        expect(failedResult.isSuccess, isFalse);
        expect(succeededResult.isSuccess, isTrue);
        expect(
          container.read(themeControllerProvider),
          const AsyncData<Appearance>(
            Appearance(
              mode: ThemeMode.dark,
              color: Color(0xff112233),
              font: AppearanceFont.orbitron,
            ),
          ),
        );
      },
    );

    test('keeps state and storage consistent across invalidate '
        'after partial reset failure', () async {
      final prefs = _PartialFailingSharedPreferences(
        initialValues: {
          AppearanceRepository.modeKey: 'dark',
          AppearanceRepository.colorKey: '#123456',
          AppearanceRepository.fontKey: 'orbitron',
        },
        failRemoveKey: AppearanceRepository.colorKey,
      );
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      const expected = Appearance(
        mode: ThemeMode.dark,
        color: Color(0xff123456),
        font: AppearanceFont.orbitron,
      );
      expect(
        container.read(themeControllerProvider),
        const AsyncData<Appearance>(expected),
      );

      final result = await container
          .read(themeControllerProvider.notifier)
          .reset();

      expect(result.isSuccess, isFalse);
      expect(result.error?.code, AppearanceErrorCode.persistenceFailed);
      expect(
        container.read(themeControllerProvider),
        const AsyncData<Appearance>(expected),
      );

      // 再起動・再構築相当の invalidate 後もロールバック済みストレージから同一テーマが復元される
      container.invalidate(themeControllerProvider);
      expect(
        container.read(themeControllerProvider),
        const AsyncData<Appearance>(expected),
      );
    });
  });
}
