import 'package:material_ui/material_ui.dart';

enum AppearanceFont {
  system('System default', null),
  orbitron('Orbitron', 'Orbitron'),
  spaceMono('Space Mono', 'Space Mono');

  new(this.label, this.family);

  final String label;
  final String? family;
}

enum AppearanceErrorCode { persistenceFailed, unknown }

@immutable
class AppearanceException implements Exception {
  const new({required this.code, this.message = ''});

  final AppearanceErrorCode code;
  final String message;

  String get displayMessage => message.isNotEmpty ? message : code.name;

  @override
  String toString() => message.isNotEmpty
      ? 'AppearanceException(${code.name}): $message'
      : 'AppearanceException(${code.name})';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppearanceException &&
        other.code == code &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(code, message);
}

@immutable
class AppearanceUpdateResult {
  const new success() : isSuccess = true, error = null;

  const new failure(AppearanceException this.error) : isSuccess = false;

  final bool isSuccess;
  final AppearanceException? error;

  @override
  String toString() => isSuccess
      ? 'AppearanceUpdateResult.success()'
      : 'AppearanceUpdateResult.failure($error)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppearanceUpdateResult &&
        other.isSuccess == isSuccess &&
        other.error == error;
  }

  @override
  int get hashCode => Object.hash(isSuccess, error);
}

@immutable
class Appearance {
  const new({
    this.mode = ThemeMode.system,
    this.color = Colors.deepPurple,
    this.font = AppearanceFont.system,
  });

  static final _hexColor = RegExp(r'^#?([0-9a-fA-F]{6})$');

  final ThemeMode mode;
  final Color color;
  final AppearanceFont font;

  String get hexColor => formatHexColor(color);

  // 透明を含む色を不透明に変換する
  static Color normalizeColor(Color color) {
    return Color(0xff000000 | (color.toARGB32() & 0xffffff));
  }

  static String formatHexColor(Color color) {
    final rgb = color.toARGB32() & 0xffffff;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static Color? parseColor(String input) {
    final match = _hexColor.firstMatch(input.trim());
    if (match == null) return null;
    return Color(0xff000000 | int.parse(match[1]!, radix: 16));
  }

  Appearance copyWith({ThemeMode? mode, Color? color, AppearanceFont? font}) {
    return Appearance(
      mode: mode ?? this.mode,
      color: color ?? this.color,
      font: font ?? this.font,
    );
  }

  ThemeData theme(Brightness brightness) {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: color,
        brightness: brightness,
      ),
      fontFamily: font.family,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Appearance &&
        other.mode == mode &&
        other.color.toARGB32() == color.toARGB32() &&
        other.font == font;
  }

  @override
  int get hashCode => Object.hash(mode, color.toARGB32(), font);
}
