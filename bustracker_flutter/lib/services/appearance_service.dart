import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stacked/stacked.dart';

/// Whether the app follows the phone's light or dark setting or is held to
/// one, kept on the device.
///
/// [load] reads the stored choice and runs in `main()` before `runApp`, so
/// the first frame already has the right theme. Listeners are told when
/// [themeMode] changes.
class AppearanceService with ListenableServiceMixin {
  AppearanceService({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  /// Where the choice is stored.
  static const themeModeKey = 'appearance/themeMode';

  final Future<SharedPreferences> Function() _preferences;

  ThemeMode _themeMode = ThemeMode.system;

  /// What the app's theme follows: the phone until the rider chooses.
  ThemeMode get themeMode => _themeMode;

  /// Reads the stored choice. An unreadable or unknown one means the phone's
  /// setting.
  Future<void> load() async {
    final String? stored;
    try {
      stored = (await _preferences()).getString(themeModeKey);
    } on Object {
      return;
    }
    final mode = ThemeMode.values.asNameMap()[stored] ?? ThemeMode.system;
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
  }

  /// Switches to [mode] at once and stores it. A failed write leaves the
  /// choice in force for this run only.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    try {
      await (await _preferences()).setString(themeModeKey, mode.name);
    } on Object {
      // Kept for this run; the next start falls back to the phone's setting.
    }
  }
}
