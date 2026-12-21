import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:resqflood_app/services/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsService settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsService.forTesting();
    await settings.load();
  });

  group('Accessibility settings persistence', () {
    test('Large Text is disabled by default', () {
      expect(settings.largeTextEnabled.value, isFalse);
      expect(settings.textScale, 1.0);
    });

    test('Large Text is saved and updates text scale', () async {
      await settings.setLargeTextEnabled(true);

      expect(settings.largeTextEnabled.value, isTrue);
      expect(settings.textScale, 1.3);

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getBool(SettingsService.largeTextKey), isTrue);
    });

    test('Voice Help is saved', () async {
      await settings.setVoiceHelpEnabled(true);

      expect(settings.voiceHelpEnabled.value, isTrue);

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getBool(SettingsService.voiceHelpKey), isTrue);
    });

    test(
      'Location Sharing is enabled by default and can be disabled',
      () async {
        expect(settings.locationSharingEnabled.value, isTrue);

        await settings.setLocationSharingEnabled(false);

        expect(settings.locationSharingEnabled.value, isFalse);

        final preferences = await SharedPreferences.getInstance();
        expect(
          preferences.getBool(SettingsService.locationSharingKey),
          isFalse,
        );
      },
    );

    test('All accessibility settings are restored after loading', () async {
      await settings.setLargeTextEnabled(true);
      await settings.setVoiceHelpEnabled(true);
      await settings.setLocationSharingEnabled(false);

      final restoredSettings = SettingsService.forTesting();
      await restoredSettings.load();

      expect(restoredSettings.largeTextEnabled.value, isTrue);
      expect(restoredSettings.voiceHelpEnabled.value, isTrue);
      expect(restoredSettings.locationSharingEnabled.value, isFalse);
      expect(restoredSettings.textScale, 1.3);
    });
  });
}
