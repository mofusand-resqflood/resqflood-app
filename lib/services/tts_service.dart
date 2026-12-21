import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'settings_service.dart';

/// Reads text aloud for the Voice Help setting (RQF-335).
///
/// [speak] does nothing while Voice Help is off, so any screen can call it
/// without checking the setting first. The voice follows the app language:
/// Bahasa Melayu (ms-MY) or English (en-US).
class TtsService {
  TtsService._({
    SettingsService? settings,
    Future<void> Function(String message, String languageTag)? speaker,
  }) : _settings = settings ?? SettingsService.instance,
       // ignore: prefer_initializing_formals
       _speaker = speaker;

  /// The one instance used by the app.
  static final TtsService instance = TtsService._();

  /// Creates a separate instance for unit tests, with a fake speaker.
  @visibleForTesting
  factory TtsService.forTesting({
    required SettingsService settings,
    required Future<void> Function(String message, String languageTag) speaker,
  }) => TtsService._(settings: settings, speaker: speaker);

  final SettingsService _settings;
  final Future<void> Function(String message, String languageTag)? _speaker;

  // Created on first use, so building a screen never needs the plugin.
  FlutterTts? _tts;

  /// The voice language for [languageCode].
  static String languageTagFor(String languageCode) =>
      languageCode == SettingsService.malay ? 'ms-MY' : 'en-US';

  /// Speaks [message] when Voice Help is on.
  Future<void> speak(String message) async {
    if (!_settings.voiceHelpEnabled.value) return;
    if (message.trim().isEmpty) return;

    final tag = languageTagFor(_settings.languageCode);
    final speaker = _speaker;
    if (speaker != null) {
      await speaker(message, tag);
      return;
    }

    final tts = _tts ??= FlutterTts();
    await tts.setLanguage(tag);
    await tts.setSpeechRate(0.45);
    await tts.setVolume(1.0);
    await tts.setPitch(1.0);
    await tts.speak(message);
  }

  /// Stops any speech that is playing.
  Future<void> stop() async {
    await _tts?.stop();
  }
}
