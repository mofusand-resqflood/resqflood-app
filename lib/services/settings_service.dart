import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device settings for the resident app (RQF-333: language).
///
/// The selected language is stored on this device in SharedPreferences under
/// [languageKey] and is applied to the whole app through [locale].
/// `main.dart` listens to [locale], so changing it switches the app language
/// straight away.
///
/// Note: the "Location Sharing" setting from RQF-320 is stored under the
/// SharedPreferences key `resident_location_sharing_enabled` and is read by
/// `ShareLinkService`. This service does not read, write or rename that key.
class SettingsService {
  SettingsService._({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  /// The one instance used by the app.
  static final SettingsService instance = SettingsService._();

  /// Creates a separate instance for unit tests.
  @visibleForTesting
  factory SettingsService.forTesting({
    Future<SharedPreferences> Function()? preferences,
  }) => SettingsService._(preferences: preferences);

  /// SharedPreferences key for the selected app language ('en' or 'ms').
  static const String languageKey = 'resident_language_code';

  /// English.
  static const String english = 'en';

  /// Bahasa Melayu.
  static const String malay = 'ms';

  /// Language codes the app supports. They match `profiles.language_code`
  /// (CHECK language_code IN ('en', 'ms')).
  static const List<String> supportedLanguageCodes = [english, malay];

  /// Used when nothing valid is saved.
  static const String defaultLanguageCode = english;

  final Future<SharedPreferences> Function() _preferences;

  /// Current app language. `main.dart` rebuilds MaterialApp when it changes.
  final ValueNotifier<Locale> locale = ValueNotifier<Locale>(
    const Locale(defaultLanguageCode),
  );

  /// Current language code ('en' or 'ms').
  String get languageCode => locale.value.languageCode;

  /// True when [code] is 'en' or 'ms'.
  static bool isSupportedLanguage(String? code) =>
      code != null && supportedLanguageCodes.contains(code.trim());

  /// Returns a supported code, or English when [code] is not supported.
  static String normalizeLanguageCode(String? code) =>
      isSupportedLanguage(code) ? code!.trim() : defaultLanguageCode;

  /// Reads the saved language and applies it. Call once at app start.
  ///
  /// If the value cannot be read, the app stays in English.
  Future<void> load() async {
    try {
      final preferences = await _preferences();
      final saved = preferences.getString(languageKey);
      locale.value = Locale(normalizeLanguageCode(saved));
    } catch (_) {
      locale.value = const Locale(defaultLanguageCode);
    }
  }

  /// True when the resident has chosen a language on this device before.
  Future<bool> hasSavedLanguage() async {
    try {
      final preferences = await _preferences();
      return isSupportedLanguage(preferences.getString(languageKey));
    } catch (_) {
      return false;
    }
  }

  /// Applies [code] to the app and stores it on this device.
  ///
  /// Throws [ArgumentError] when [code] is not 'en' or 'ms'.
  /// Throws [StateError] when the value could not be stored. The app
  /// language still changes for this session in that case.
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
}