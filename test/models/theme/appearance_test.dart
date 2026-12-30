import 'package:cyberpunk_clock/models/theme/appearance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Appearance', () {
    test('defaults to system mode, deepPurple, and system font', () {
      const appearance = Appearance();

      expect(appearance.mode, ThemeMode.system);
      expect(appearance.color.toARGB32(), Colors.deepPurple.toARGB32());
      expect(appearance.font, AppearanceFont.system);
    });

    test('formats and parses valid hex colors', () {
      const color = Color(0xff12ab34);

      expect(Appearance.formatHexColor(color), '#12AB34');
      expect(const Appearance(color: color).hexColor, '#12AB34');
      expect(Appearance.parseColor('#12ab34')?.toARGB32(), 0xff12ab34);
      expect(Appearance.parseColor(' 12AB34 ')?.toARGB32(), 0xff12ab34);
    });

    test('normalizeColor drops alpha to produce opaque RGB', () {
      const translucent = Color(0x8012ab34);

      expect(Appearance.normalizeColor(translucent).toARGB32(), 0xff12ab34);
    });

    test('returns null for invalid hex color strings', () {
      expect(Appearance.parseColor(''), isNull);
      expect(Appearance.parseColor('#FFF'), isNull);
      expect(Appearance.parseColor('#FF123456'), isNull);
      expect(Appearance.parseColor('#GGGGGG'), isNull);
      expect(Appearance.parseColor('not-a-color'), isNull);
    });

    test('supports equality across MaterialColor and Color with same ARGB', () {
      const fromMaterial = Appearance();
      final fromColor = Appearance(color: Color(Colors.deepPurple.toARGB32()));

      expect(fromMaterial, fromColor);
      expect(fromMaterial.hashCode, fromColor.hashCode);
    });

    test('copyWith updates only specified fields', () {
      const base = Appearance();
      final updated = base.copyWith(
        mode: ThemeMode.dark,
        font: AppearanceFont.orbitron,
      );

      expect(updated.mode, ThemeMode.dark);
      expect(updated.color.toARGB32(), base.color.toARGB32());
      expect(updated.font, AppearanceFont.orbitron);
    });

    test('builds ThemeData with matching brightness and font family', () {
      const appearance = Appearance(
        mode: ThemeMode.dark,
        color: Color(0xff123456),
        font: AppearanceFont.spaceMono,
      );

      final darkTheme = appearance.theme(Brightness.dark);
      expect(darkTheme.brightness, Brightness.dark);
      expect(darkTheme.textTheme.bodyMedium?.fontFamily, 'Space Mono');
      expect(darkTheme.splashFactory, NoSplash.splashFactory);
      expect(darkTheme.splashColor, Colors.transparent);
    });
  });

  group('AppearanceException & AppearanceUpdateResult', () {
    test('displayMessage falls back to error code name when message empty', () {
      const emptyMessage = AppearanceException(
        code: AppearanceErrorCode.persistenceFailed,
      );
      const withMessage = AppearanceException(
        code: AppearanceErrorCode.persistenceFailed,
        message: 'disk full',
      );

      expect(emptyMessage.displayMessage, 'persistenceFailed');
      expect(withMessage.displayMessage, 'disk full');
      expect(withMessage.toString(), contains('disk full'));
    });

    test('success and failure results expose expected flags and equality', () {
      const success = AppearanceUpdateResult.success();
      const error = AppearanceException(
        code: AppearanceErrorCode.persistenceFailed,
        message: 'write failed',
      );
      const failure = AppearanceUpdateResult.failure(error);

      expect(success.isSuccess, isTrue);
      expect(success.error, isNull);
      expect(failure.isSuccess, isFalse);
      expect(failure.error, error);
      expect(failure, const AppearanceUpdateResult.failure(error));
    });
  });
}
