import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguagePreference { english, hindi, roman }

enum InstructionAudioLanguage { english, hindi }

// Saves simple app preferences on the user's device.
// This is good for settings like theme because it works offline.
class AppSettingsService {
  AppSettingsService._();

  static const String _themeModeKey = 'themeMode';

  static const String _languagePreferenceKey = 'languagePreference';

  static const String _guidedAutoplayKey = 'guidedAutoplay';
  static const String _instructionAudioLanguageKey = 'instructionAudioLanguage';

  // Reads saved language preference from local device storage.
  static Future<AppLanguagePreference> loadLanguagePreference() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    final String? savedLanguage = preferences.getString(_languagePreferenceKey);

    if (savedLanguage == 'hindi') {
      return AppLanguagePreference.hindi;
    }

    if (savedLanguage == 'roman') {
      return AppLanguagePreference.roman;
    }

    return AppLanguagePreference.english;
  }

  // Reads whether guided prayer audio should autoplay by default.
  static Future<bool> loadGuidedAutoplay() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    return preferences.getBool(_guidedAutoplayKey) ?? false;
  }

  // Saves whether guided prayer audio should autoplay by default.
  static Future<void> saveGuidedAutoplay(bool shouldAutoplay) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    await preferences.setBool(_guidedAutoplayKey, shouldAutoplay);
  }

  // Reads preferred instruction audio language.
  static Future<InstructionAudioLanguage> loadInstructionAudioLanguage() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    final String? savedLanguage = preferences.getString(
      _instructionAudioLanguageKey,
    );

    if (savedLanguage == 'hindi') {
      return InstructionAudioLanguage.hindi;
    }

    return InstructionAudioLanguage.english;
  }

  // Saves preferred instruction audio language.
  static Future<void> saveInstructionAudioLanguage(
    InstructionAudioLanguage language,
  ) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    await preferences.setString(_instructionAudioLanguageKey, language.name);
  }

  // Saves selected language preference to local device storage.
  static Future<void> saveLanguagePreference(
    AppLanguagePreference languagePreference,
  ) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    await preferences.setString(
      _languagePreferenceKey,
      languagePreference.name,
    );
  }

  // Reads saved theme mode from local device storage.
  static Future<ThemeMode> loadThemeMode() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    final String? savedThemeMode = preferences.getString(_themeModeKey);

    if (savedThemeMode == 'light') {
      return ThemeMode.light;
    }

    if (savedThemeMode == 'dark') {
      return ThemeMode.dark;
    }

    return ThemeMode.system;
  }

  // Saves selected theme mode to local device storage.
  static Future<void> saveThemeMode(ThemeMode themeMode) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    String valueToSave = 'system';

    if (themeMode == ThemeMode.light) {
      valueToSave = 'light';
    }

    if (themeMode == ThemeMode.dark) {
      valueToSave = 'dark';
    }

    await preferences.setString(_themeModeKey, valueToSave);
  }

  // Clears saved local app preferences from this device.
  static Future<void> resetPreferences() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    await preferences.remove(_themeModeKey);
    await preferences.remove(_languagePreferenceKey);
    await preferences.remove(_guidedAutoplayKey);
    await preferences.remove(_instructionAudioLanguageKey);
  }
}
