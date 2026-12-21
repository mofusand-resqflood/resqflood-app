import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  SettingsService._({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  static final SettingsService instance = SettingsService._();

  @visibleForTesting
  factory SettingsService.forTesting({
    Future<SharedPreferences> Function()? preferences,
  }) => SettingsService._(preferences: preferences);

  static const String languageKey = 'resident_language_code';
  static const String largeTextKey = 'resident_large_text_enabled';
  static const String voiceHelpKey = 'resident_voice_help_enabled';
  static const String locationSharingKey = 'resident_location_sharing_enabled';

  static const bool defaultLocationSharingEnabled = true;
  static const String english = 'en';
  static const String malay = 'ms';
  static const List<String> supportedLanguageCodes = [english, malay];
  static const String defaultLanguageCode = english;

  final Future<SharedPreferences> Function() _preferences;

  final ValueNotifier<Locale> locale = ValueNotifier<Locale>(
    const Locale(defaultLanguageCode),
  );
  final ValueNotifier<bool> largeTextEnabled = ValueNotifier(false);
  final ValueNotifier<bool> voiceHelpEnabled = ValueNotifier(false);
  final ValueNotifier<bool> locationSharingEnabled = ValueNotifier(
    defaultLocationSharingEnabled,
  );

  String get languageCode => locale.value.languageCode;
  double get textScale => largeTextEnabled.value ? 1.3 : 1.0;

  static bool isSupportedLanguage(String? code) =>
      code != null && supportedLanguageCodes.contains(code.trim());

  static String normalizeLanguageCode(String? code) =>
      isSupportedLanguage(code) ? code!.trim() : defaultLanguageCode;

  Future<void> load() async {
    try {
      final preferences = await _preferences();
      locale.value = Locale(
        normalizeLanguageCode(preferences.getString(languageKey)),
      );
      largeTextEnabled.value = preferences.getBool(largeTextKey) ?? false;
      voiceHelpEnabled.value = preferences.getBool(voiceHelpKey) ?? false;
      locationSharingEnabled.value =
          preferences.getBool(locationSharingKey) ??
          defaultLocationSharingEnabled;
    } catch (_) {
      locale.value = const Locale(defaultLanguageCode);
      largeTextEnabled.value = false;
      voiceHelpEnabled.value = false;
      locationSharingEnabled.value = defaultLocationSharingEnabled;
    }
  }

  Future<bool> hasSavedLanguage() async {
    try {
      final preferences = await _preferences();
      return isSupportedLanguage(preferences.getString(languageKey));
    } catch (_) {
      return false;
    }
  }

  Future<void> setLanguageCode(String code) async {
    final trimmed = code.trim();
    if (!isSupportedLanguage(trimmed)) {
      throw ArgumentError.value(code, 'code', 'Unsupported language');
    }

    locale.value = Locale(trimmed);
    final preferences = await _preferences();
    final stored = await preferences.setString(languageKey, trimmed);
    if (!stored) {
      throw StateError('The selected language could not be stored.');
    }
  }

  Future<void> setLargeTextEnabled(bool enabled) async {
    await _saveBool(largeTextKey, enabled);
    largeTextEnabled.value = enabled;
  }

  Future<void> setVoiceHelpEnabled(bool enabled) async {
    await _saveBool(voiceHelpKey, enabled);
    voiceHelpEnabled.value = enabled;
  }

  Future<void> setLocationSharingEnabled(bool enabled) async {
    await _saveBool(locationSharingKey, enabled);
    locationSharingEnabled.value = enabled;
  }

  Future<void> _saveBool(String key, bool value) async {
    final preferences = await _preferences();
    if (!await preferences.setBool(key, value)) {
      throw StateError('The setting could not be stored.');
    }
  }
}
