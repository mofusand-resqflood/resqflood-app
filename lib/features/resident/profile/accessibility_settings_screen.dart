import 'package:flutter/material.dart';

import '../../../services/settings_service.dart';
import '../../../services/tts_service.dart';

/// Accessibility & privacy settings (RQF-335).
///
/// Three switches: Large Text, Voice Help and Location Sharing. Each one is
/// saved on the phone straight away and restored the next time the app opens.
class AccessibilitySettingsScreen extends StatelessWidget {
  const AccessibilitySettingsScreen({super.key});

  Future<void> _save(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to save this setting. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Accessibility & privacy')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            settings.largeTextEnabled,
            settings.voiceHelpEnabled,
            settings.locationSharingEnabled,
          ]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Make ResQFlood easier to use',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Adjust text size, enable spoken assistance, and control '
                'whether your location can be shared.',
              ),
              const SizedBox(height: 20),
              Card(
                child: SwitchListTile(
                  key: const Key('accessibility_large_text_switch'),
                  secondary: const Icon(Icons.text_fields),
                  title: const Text('Large Text'),
                  subtitle: const Text(
                    'Increase text size throughout the app.',
                  ),
                  value: settings.largeTextEnabled.value,
                  onChanged: (value) =>
                      _save(context, () => settings.setLargeTextEnabled(value)),
                ),
              ),
              Card(
                child: SwitchListTile(
                  key: const Key('accessibility_voice_help_switch'),
                  secondary: const Icon(Icons.record_voice_over_outlined),
                  title: const Text('Voice Help'),
                  subtitle: const Text(
                    'Enable spoken assistance and instructions.',
                  ),
                  value: settings.voiceHelpEnabled.value,
                  onChanged: (value) =>
                      _save(context, () => settings.setVoiceHelpEnabled(value)),
                ),
              ),
              if (settings.voiceHelpEnabled.value)
                OutlinedButton.icon(
                  key: const Key('accessibility_test_voice_button'),
                  onPressed: () => _save(
                    context,
                    () => TtsService.instance.speak(
                      settings.languageCode == SettingsService.malay
                          ? 'Selamat datang ke ResQFlood. Bantuan suara telah diaktifkan.'
                          : 'Welcome to ResQFlood. Voice help is enabled.',
                    ),
                  ),
                  icon: const Icon(Icons.volume_up_outlined),
                  label: const Text('Test voice help'),
                ),
              const SizedBox(height: 8),
              Card(
                child: SwitchListTile(
                  key: const Key('accessibility_location_sharing_switch'),
                  secondary: const Icon(Icons.location_on_outlined),
                  title: const Text('Location Sharing'),
                  subtitle: const Text(
                    'Allow your location to be included in share links.',
                  ),
                  value: settings.locationSharingEnabled.value,
                  onChanged: (value) => _save(
                    context,
                    () => settings.setLocationSharingEnabled(value),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'When Location Sharing is off, your location will not be '
                'included when creating a share link.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
