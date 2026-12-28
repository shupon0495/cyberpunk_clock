import 'package:cyberpunk_clock/models/theme/appearance.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 実際にsharedPreferenceを触って読み出しや登録を行う
class AppearanceRepository {
  const new(this._preferences);

  static const modeKey = 'appearance.mode';
  static const colorKey = 'appearance.color';
  static const fontKey = 'appearance.font';
  static const List<String> _keys = [modeKey, colorKey, fontKey];

  final SharedPreferences _preferences;

  Appearance load() {
    final rawMode = _readString(modeKey);
    final rawColor = _readString(colorKey);
    final rawFont = _readString(fontKey);

    return Appearance(
      mode: ThemeMode.values.asNameMap()[rawMode?.trim()] ?? ThemeMode.system,
      color: rawColor != null
          ? Appearance.parseColor(rawColor) ?? Colors.deepPurple
          : Colors.deepPurple,
      font:
          AppearanceFont.values.asNameMap()[rawFont?.trim()] ??
          AppearanceFont.system,
    );
  }

  Future<void> saveMode(ThemeMode mode) => _saveString(modeKey, mode.name);

  Future<void> saveColor(Color color) =>
      _saveString(colorKey, Appearance.formatHexColor(color));

  Future<void> saveFont(AppearanceFont font) => _saveString(fontKey, font.name);

  Future<void> reset() async {
    final backup = <String, String>{};
    for (final key in _keys) {
      final value = _readString(key);
      if (value != null) {
        backup[key] = value;
      }
    }

    final removedKeys = <String>[];
    try {
      for (final key in _keys) {
        await _removeKey(key);
        removedKeys.add(key);
      }
    } on AppearanceException {
      for (final key in removedKeys) {
        final previousValue = backup[key];
        if (previousValue != null) {
          try {
            await _preferences.setString(key, previousValue);
          } on Object {
            // ロールバック失敗時は元の削除失敗エラーを優先する
          }
        }
      }
      rethrow;
    }
  }

  String? _readString(String key) {
    final raw = _preferences.get(key);
    return raw is String ? raw : null;
  }

  Future<void> _saveString(String key, String value) async {
    try {
      final saved = await _preferences.setString(key, value);
      if (!saved) {
        throw AppearanceException(
          code: AppearanceErrorCode.persistenceFailed,
          message: 'Failed to save $key.',
        );
      }
    } on AppearanceException {
      rethrow;
    } on Object catch (error) {
      throw AppearanceException(
        code: AppearanceErrorCode.persistenceFailed,
        message: 'Failed to save $key: $error',
      );
    }
  }

  Future<void> _removeKey(String key) async {
    try {
      final removed = await _preferences.remove(key);
      if (!removed) {
        throw AppearanceException(
          code: AppearanceErrorCode.persistenceFailed,
          message: 'Failed to remove $key.',
        );
      }
    } on AppearanceException {
      rethrow;
    } on Object catch (error) {
      throw AppearanceException(
        code: AppearanceErrorCode.persistenceFailed,
        message: 'Failed to remove $key: $error',
      );
    }
  }
}
