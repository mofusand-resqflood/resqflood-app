import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device settings for the resident app (RQF-333: language, RQF-335:
/// accessibility and privacy).
///
/// The selected language is stored on this device in SharedPreferences under
/// [languageKey] and is applied to the whole app through [locale].
/// `main.dart` listens to [locale], so changing it switches the app language
/// straight away.
///
/// RQF-335 adds three switches, all stored on this device:
///  * Large Text: [largeTextEnabled], applied by `main.dart` to every screen.
///  * Voice Help: [voiceHelpEnabled], used by `TtsService`.
///  * Location Sharing: [locationSharingEnabled]. It uses the same
///    SharedPreferences key (`resident_location_sharing_enabled`) that
///    `ShareLinkService` already reads (RQF-320), so turning it off stops the
///    location from being added to a share link. The key is not renamed.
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

  /// SharedPreferences keys for the RQF-335 switches.
  static const String largeTextKey = 'resident_large_text_enabled';
  static const String voiceHelpKey = 'resident_voice_help_enabled';
  static const String locationSharingKey = 'resident_location_sharing_enabled';

  /// Location Sharing is on until the resident turns it off (as in RQF-320).
  static const bool defaultLocationSharingEnabled = true;

  /// Text size used when Large Text is on.
  static const double largeTextScale = 1.3;

  final Future<SharedPreferences> Function() _preferences;

  /// Current app language. `main.dart` rebuilds MaterialApp when it changes.
  final ValueNotifier<Locale> locale = ValueNotifier<Locale>(
    const Locale(defaultLanguageCode),
  );

  /// Large Text switch. Off by default.
  final ValueNotifier<bool> largeTextEnabled = ValueNotifier<bool>(false);

  /// Voice Help switch. Off by default.
  final ValueNotifier<bool> voiceHelpEnabled = ValueNotifier<bool>(false);

  /// Location Sharing switch. On by default.
  final ValueNotifier<bool> locationSharingEnabled = ValueNotifier<bool>(
    defaultLocationSharingEnabled,
  );

  /// Current language code ('en' or 'ms').
  String get languageCode => locale.value.languageCode;

  /// The text scale for the current Large Text setting.
  double get textScale => largeTextEnabled.value ? largeTextScale : 1.0;

  /// The text scaler the app should use.
  ///
  /// Large Text off: the phone's own setting ([system]) is kept.
  /// Large Text on: at least [largeTextScale], or the phone's setting when
  /// that is already larger.
  static TextScaler textScalerFor(
    TextScaler system, {
    required bool largeText,
  }) {
    if (!largeText) return system;
    final current = system.scale(1);
    return TextScaler.linear(
      current > largeTextScale ? current : largeTextScale,
    );
  }

  /// True when [code] is 'en' or 'ms'.
  static bool isSupportedLanguage(String? code) =>
      code != null && supportedLanguageCodes.contains(code.trim());

  /// Returns a supported code, or English when [code] is not supported.
  static String normalizeLanguageCode(String? code) =>
      isSupportedLanguage(code) ? code!.trim() : defaultLanguageCode;

  /// Reads the saved language and applies it. Call once at app start.
  ///
  /// If the values cannot be read, the app stays in English with the default
  /// switches.
  Future<void> load() async {
    try {
      final preferences = await _preferences();
      final saved = preferences.getString(languageKey);
      locale.value = Locale(normalizeLanguageCode(saved));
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

  /// Turns Large Text on or off and stores it on this device.
  ///
  /// Throws [StateError] when the value could not be stored. The switch only
  /// changes after the value is stored, so the screen never shows a setting
  /// that was not saved.
  Future<void> setLargeTextEnabled(bool enabled) async {
    await _saveBool(largeTextKey, enabled);
    largeTextEnabled.value = enabled;
  }

  /// Turns Voice Help on or off and stores it on this device.
  Future<void> setVoiceHelpEnabled(bool enabled) async {
    await _saveBool(voiceHelpKey, enabled);
    voiceHelpEnabled.value = enabled;
  }

  /// Turns Location Sharing on or off and stores it on this device.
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
