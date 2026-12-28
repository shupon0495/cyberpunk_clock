import 'package:cyberpunk_clock/models/theme/appearance.dart';
import 'package:cyberpunk_clock/repositories/theme/appearance_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingSharedPreferences implements SharedPreferences {
  new({
    this.setStringResult = true,
    this.removeResult = true,
    this.throwOnSetString = false,
    this.throwOnRemove = false,
  });

  final bool setStringResult;
  final bool removeResult;
  final bool throwOnSetString;
  final bool throwOnRemove;

  @override
  Future<bool> setString(String key, String value) async {
    if (throwOnSetString) {
      throw StateError('storage error');
    }
    return setStringResult;
  }

  @override
  Future<bool> remove(String key) async {
    if (throwOnRemove) {
      throw StateError('remove error');
    }
    return removeResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AppearanceRepository', () {
    test('load returns defaults when no keys are stored', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = AppearanceRepository(preferences);

      expect(repository.load(), const Appearance());
    });

    test('load restores saved per-field keys', () async {
      SharedPreferences.setMockInitialValues({
        AppearanceRepository.modeKey: 'dark',
        AppearanceRepository.colorKey: '#123456',
        AppearanceRepository.fontKey: 'orbitron',
      });
      final preferences = await SharedPreferences.getInstance();
      final repository = AppearanceRepository(preferences);

      expect(
        repository.load(),
        const Appearance(
          mode: ThemeMode.dark,
          color: Color(0xff123456),
          font: AppearanceFont.orbitron,
        ),
      );
    });

    test(
      'load falls back only for corrupted fields without affecting valid ones',
      () async {
        SharedPreferences.setMockInitialValues({
          AppearanceRepository.modeKey: 'invalid_mode',
          AppearanceRepository.colorKey: '#ABCDEF',
          AppearanceRepository.fontKey: 'spaceMono',
        });
        final preferences = await SharedPreferences.getInstance();
        final repository = AppearanceRepository(preferences);

        expect(
          repository.load(),
          const Appearance(
            color: Color(0xffabcdef),
            font: AppearanceFont.spaceMono,
          ),
        );
      },
    );

    test(
      'load handles mismatched value types without throwing TypeError',
      () async {
        SharedPreferences.setMockInitialValues({
          AppearanceRepository.modeKey: 123,
          AppearanceRepository.colorKey: true,
          AppearanceRepository.fontKey: 'orbitron',
        });
        final preferences = await SharedPreferences.getInstance();
        final repository = AppearanceRepository(preferences);

        expect(
          repository.load(),
          const Appearance(font: AppearanceFont.orbitron),
        );
      },
    );

    test('saveMode, saveColor, saveFont, and reset persist changes', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = AppearanceRepository(preferences);

      await repository.saveMode(ThemeMode.light);
      await repository.saveColor(const Color(0xff00ffaa));
      await repository.saveFont(AppearanceFont.spaceMono);

      expect(preferences.getString(AppearanceRepository.modeKey), 'light');
      expect(preferences.getString(AppearanceRepository.colorKey), '#00FFAA');
      expect(preferences.getString(AppearanceRepository.fontKey), 'spaceMono');
      expect(
        repository.load(),
        const Appearance(
          mode: ThemeMode.light,
          color: Color(0xff00ffaa),
          font: AppearanceFont.spaceMono,
        ),
      );

      await repository.reset();

      expect(preferences.get(AppearanceRepository.modeKey), isNull);
      expect(preferences.get(AppearanceRepository.colorKey), isNull);
      expect(preferences.get(AppearanceRepository.fontKey), isNull);
      expect(repository.load(), const Appearance());
    });

    test(
      'throws AppearanceException when setString returns false or throws',
      () async {
        final falseRepo = AppearanceRepository(
          _FailingSharedPreferences(setStringResult: false),
        );
        await expectLater(
          falseRepo.saveMode(ThemeMode.dark),
          throwsA(
            isA<AppearanceException>().having(
              (e) => e.code,
              'code',
              AppearanceErrorCode.persistenceFailed,
            ),
          ),
        );

        final throwingRepo = AppearanceRepository(
          _FailingSharedPreferences(throwOnSetString: true),
        );
        await expectLater(
          throwingRepo.saveColor(const Color(0xff112233)),
          throwsA(
            isA<AppearanceException>().having(
              (e) => e.code,
              'code',
              AppearanceErrorCode.persistenceFailed,
            ),
          ),
        );
      },
    );

    test(
      'throws AppearanceException when remove returns false or throws',
      () async {
        final falseRepo = AppearanceRepository(
          _FailingSharedPreferences(removeResult: false),
        );
        await expectLater(
          falseRepo.reset(),
          throwsA(
            isA<AppearanceException>().having(
              (e) => e.code,
              'code',
              AppearanceErrorCode.persistenceFailed,
            ),
          ),
        );

        final throwingRepo = AppearanceRepository(
          _FailingSharedPreferences(throwOnRemove: true),
        );
        await expectLater(
          throwingRepo.reset(),
          throwsA(
            isA<AppearanceException>().having(
              (e) => e.code,
              'code',
              AppearanceErrorCode.persistenceFailed,
            ),
          ),
        );
      },
    );
  });
}
