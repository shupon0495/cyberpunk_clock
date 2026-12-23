import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppearanceFont {
  system('System default', null),
  orbitron('Orbitron', 'Orbitron'),
  spaceMono('Space Mono', 'Space Mono');

  new(this.label, this.family);

  final String label;
  final String? family;
}

class Appearance {
  const new({
    this.mode = ThemeMode.system,
    this.color = Colors.deepPurple,
    this.font = AppearanceFont.system,
  });

  factory load(SharedPreferences? preferences) {
    final fields = preferences?.getString(_key)?.split(',') ?? [];
    if (fields.length != 3) return const Appearance();

    return Appearance(
      mode: ThemeMode.values.asNameMap()[fields[0]] ?? ThemeMode.system,
      color: parseColor(fields[1]) ?? Colors.deepPurple,
      font:
          AppearanceFont.values.asNameMap()[fields[2]] ?? AppearanceFont.system,
    );
  }

  static const _key = 'appearance';
  static final _hexColor = RegExp(r'^#?([0-9a-fA-F]{6})$');

  final ThemeMode mode;
  final Color color;
  final AppearanceFont font;

  String get hexColor {
    final rgb = color.toARGB32() & 0xffffff;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static Color? parseColor(String input) {
    final match = _hexColor.firstMatch(input.trim());
    if (match == null) return null;
    return Color(0xff000000 | int.parse(match[1]!, radix: 16));
  }

  Future<bool> save(SharedPreferences preferences) =>
      preferences.setString(_key, '${mode.name},$hexColor,${font.name}');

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
    );
  }
}
