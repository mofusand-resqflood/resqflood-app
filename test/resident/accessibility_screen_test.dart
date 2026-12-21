// RQF-335 | Resident | Accessibility & privacy screen, Large Text, Voice Help
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/profile/accessibility_settings_screen.dart';
import 'package:resqflood_app/services/settings_service.dart';
import 'package:resqflood_app/services/share_link_service.dart';
import 'package:resqflood_app/services/tts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _largeText = Key('accessibility_large_text_switch');
const _voiceHelp = Key('accessibility_voice_help_switch');
const _location = Key('accessibility_location_sharing_switch');
const _testVoice = Key('accessibility_test_voice_button');

/// Builds the screen the same way main.dart does: Large Text is applied
/// through the app's text scaler.
Widget _app({Widget? home}) => MaterialApp(
  home: home ?? const AccessibilitySettingsScreen(),
  builder: (context, child) => ValueListenableBuilder<bool>(
    valueListenable: SettingsService.instance.largeTextEnabled,
    builder: (context, large, _) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: SettingsService.textScalerFor(
          MediaQuery.textScalerOf(context),
          largeText: large,
        ),
      ),
      child: child!,
    ),
  ),
);

bool _isOn(WidgetTester tester, Key key) =>
    tester.widget<SwitchListTile>(find.byKey(key)).value;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.instance.load();
  });

  group('RQF-335 text scaler', () {
    test('Large Text off keeps the phone text size', () {
      final scaler = SettingsService.textScalerFor(
        const TextScaler.linear(1.5),
        largeText: false,
      );
      expect(scaler.scale(10), 15);
    });

    test('Large Text on makes text 1.3 times bigger', () {
      final scaler = SettingsService.textScalerFor(
        TextScaler.noScaling,
        largeText: true,
      );
      expect(scaler.scale(10), closeTo(13, 0.001));
    });

    test('Large Text on never makes text smaller than the phone setting', () {
      final scaler = SettingsService.textScalerFor(
        const TextScaler.linear(1.6),
        largeText: true,
      );
      expect(scaler.scale(10), closeTo(16, 0.001));
    });
  });

  group('RQF-335 accessibility screen', () {
    testWidgets('shows the three switches with their default values', (
      tester,
    ) async {
      await tester.pumpWidget(_app());

      expect(_isOn(tester, _largeText), isFalse);
      expect(_isOn(tester, _voiceHelp), isFalse);
      expect(_isOn(tester, _location), isTrue);
      expect(find.byKey(_testVoice), findsNothing);
    });

    testWidgets('Large Text switch is saved and scales the text', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      final before = tester.getSize(find.text('Large Text')).height;

      await tester.tap(find.byKey(_largeText));
      await tester.pumpAndSettle();

      expect(_isOn(tester, _largeText), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(SettingsService.largeTextKey), isTrue);
      expect(
        tester.getSize(find.text('Large Text')).height,
        greaterThan(before),
      );
    });

    testWidgets('Voice Help switch is saved and shows the test button', (
      tester,
    ) async {
      await tester.pumpWidget(_app());

      await tester.tap(find.byKey(_voiceHelp));
      await tester.pumpAndSettle();

      expect(_isOn(tester, _voiceHelp), isTrue);
      expect(find.byKey(_testVoice), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(SettingsService.voiceHelpKey), isTrue);
    });

    testWidgets(
      'Location Sharing switch is saved and the share link obeys it',
      (tester) async {
        await tester.pumpWidget(_app());
        expect(await ShareLinkService().isLocationSharingEnabled(), isTrue);

        await tester.tap(find.byKey(_location));
        await tester.pumpAndSettle();

        expect(_isOn(tester, _location), isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(SettingsService.locationSharingKey), isFalse);
        expect(await ShareLinkService().isLocationSharingEnabled(), isFalse);
      },
    );

    testWidgets('saved switches are restored when the screen opens again', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        SettingsService.largeTextKey: true,
        SettingsService.voiceHelpKey: true,
        SettingsService.locationSharingKey: false,
      });
      await SettingsService.instance.load();

      await tester.pumpWidget(_app());

      expect(_isOn(tester, _largeText), isTrue);
      expect(_isOn(tester, _voiceHelp), isTrue);
      expect(_isOn(tester, _location), isFalse);
    });

    testWidgets('fits a small phone with Large Text on', (tester) async {
      tester.view.physicalSize = const Size(320 * 2, 568 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        SettingsService.largeTextKey: true,
        SettingsService.voiceHelpKey: true,
      });
      await SettingsService.instance.load();

      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      // No yellow overflow stripes or other layout errors.
      expect(tester.takeException(), isNull);

      // Every switch can still be reached by scrolling.
      for (final key in [_largeText, _voiceHelp, _location]) {
        await tester.scrollUntilVisible(
          find.byKey(key),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(key), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('RQF-335 Voice Help (TtsService)', () {
    late SettingsService settings;
    late List<(String, String)> spoken;
    late TtsService tts;

    setUp(() async {
      settings = SettingsService.forTesting();
      await settings.load();
      spoken = [];
      tts = TtsService.forTesting(
        settings: settings,
        speaker: (message, tag) async => spoken.add((message, tag)),
      );
    });

    test('says nothing while Voice Help is off', () async {
      await tts.speak('Hello');
      expect(spoken, isEmpty);
    });

    test('speaks in English when Voice Help is on', () async {
      await settings.setVoiceHelpEnabled(true);
      await tts.speak('Hello');
      expect(spoken, [('Hello', 'en-US')]);
    });

    test('speaks in Bahasa Melayu when the app language is Malay', () async {
      await settings.setVoiceHelpEnabled(true);
      await settings.setLanguageCode(SettingsService.malay);
      await tts.speak('Selamat datang');
      expect(spoken, [('Selamat datang', 'ms-MY')]);
    });

    test('ignores an empty message', () async {
      await settings.setVoiceHelpEnabled(true);
      await tts.speak('   ');
      expect(spoken, isEmpty);
    });
  });
}
