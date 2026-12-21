import 'package:flutter_tts/flutter_tts.dart';

import 'settings_service.dart';

class TtsService {
  TtsService._();

  static final TtsService instance = TtsService._();

  final FlutterTts _tts = FlutterTts();

  Future<void> speak(String message) async {
    if (!SettingsService.instance.voiceHelpEnabled.value) return;
    if (message.trim().isEmpty) return;

    await _tts.setLanguage(
      SettingsService.instance.languageCode == 'ms' ? 'ms-MY' : 'en-US',
    );
    await _tts.setSpeechRate(0.45);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    await _tts.speak(message);
  }

  Future<void> stop() async {
    await _tts.stop();
  }
}
