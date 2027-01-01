import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/l10n/app_localizations.dart';
import 'package:resqflood_app/models/household_profile.dart';
import 'package:resqflood_app/services/profile_service.dart';
import 'package:resqflood_app/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// RQF-333: language setting, profile validation and household count.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsService language', () {
    test('defaults to English when nothing is saved', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService.forTesting();

      await settings.load();

      expect(settings.languageCode, 'en');
      expect(await settings.hasSavedLanguage(), isFalse);
    });

    test('stores Bahasa Melayu and applies it to the locale', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService.forTesting();

      await settings.setLanguageCode('ms');

      expect(settings.locale.value, const Locale('ms'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SettingsService.languageKey), 'ms');
      expect(await settings.hasSavedLanguage(), isTrue);
    });

    test('loads the saved language on start', () async {
      SharedPreferences.setMockInitialValues({
        SettingsService.languageKey: 'ms',
      });
      final settings = SettingsService.forTesting();

      await settings.load();

      expect(settings.languageCode, 'ms');
    });

    test('ignores an unsupported saved value', () async {
      SharedPreferences.setMockInitialValues({
        SettingsService.languageKey: 'fr',
      });
      final settings = SettingsService.forTesting();

      await settings.load();

      expect(settings.languageCode, 'en');
    });

    test('rejects an unsupported language code', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService.forTesting();

      expect(() => settings.setLanguageCode('fr'), throwsArgumentError);
      expect(settings.languageCode, 'en');
    });

    test('does not touch the RQF-320 location sharing key', () async {
      SharedPreferences.setMockInitialValues({
        'resident_location_sharing_enabled': false,
      });
      final settings = SettingsService.forTesting();

      await settings.setLanguageCode('ms');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('resident_location_sharing_enabled'), isFalse);
    });

    test('Bahasa Melayu strings exist for the profile screen', () {
      final ms = lookupAppLocalizations(const Locale('ms'));
      final en = lookupAppLocalizations(const Locale('en'));

      expect(ms.profileSaveButton, 'Simpan Profil');
      expect(en.profileSaveButton, 'Save Profile');
      expect(ms.ppsQrShortcutTitle, 'QR Pendaftaran PPS');
    });
  });

  group('Profile validation', () {
    test('full name is required and 2 to 100 characters', () {
      expect(
        ProfileService.validateFullName(''),
        ProfileFieldError.nameRequired,
      );
      expect(
        ProfileService.validateFullName('   '),
        ProfileFieldError.nameRequired,
      );
      expect(
        ProfileService.validateFullName('A'),
        ProfileFieldError.nameLength,
      );
      expect(
        ProfileService.validateFullName('A' * 101),
        ProfileFieldError.nameLength,
      );
      expect(ProfileService.validateFullName('Siti Aminah'), isNull);
    });

    test('phone uses the Malaysian mobile rule', () {
      expect(ProfileService.validatePhone('0123456789'), isNull);
      expect(ProfileService.validatePhone('+60123456789'), isNull);
      expect(ProfileService.validatePhone('60123456789'), isNull);
      expect(
        ProfileService.validatePhone('12345'),
        ProfileFieldError.phoneInvalid,
      );
      expect(ProfileService.validatePhone(''), ProfileFieldError.phoneInvalid);
    });

    test('phone is saved in +60 format', () {
      expect(ProfileService.formatPhone('012-345 6789'), '+60123456789');
      expect(ProfileService.formatPhone('+60123456789'), '+60123456789');
    });

    test('address is required and 5 to 300 characters', () {
      expect(
        ProfileService.validateAddress(''),
        ProfileFieldError.addressRequired,
      );
      expect(
        ProfileService.validateAddress('Jln'),
        ProfileFieldError.addressLength,
      );
      expect(
        ProfileService.validateAddress('A' * 301),
        ProfileFieldError.addressLength,
      );
      expect(
        ProfileService.validateAddress('12 Jalan Mawar, Johor Bahru'),
        isNull,
      );
    });

    test('language must be en or ms', () {
      expect(ProfileService.validateLanguageCode('en'), isNull);
      expect(ProfileService.validateLanguageCode('ms'), isNull);
      expect(
        ProfileService.validateLanguageCode('fr'),
        ProfileFieldError.languageInvalid,
      );
    });

    test('household needs at least one person', () {
      expect(
        ProfileService.validateHousehold(const HouseholdProfile()),
        ProfileFieldError.householdEmpty,
      );
      expect(
        ProfileService.validateHousehold(const HouseholdProfile(adults: 1)),
        isNull,
      );
    });

    test('medical and mobility notes are limited to 500 characters', () {
      expect(
        ProfileService.validateHousehold(
          HouseholdProfile(adults: 1, medicalNotes: 'a' * 501),
        ),
        ProfileFieldError.notesTooLong,
      );
      expect(
        ProfileService.validateHousehold(
          HouseholdProfile(adults: 1, mobilityNotes: 'a' * 501),
        ),
        ProfileFieldError.notesTooLong,
      );
    });
  });

  group('Household count for the SOS form', () {
    test('adds adults, elderly and children', () {
      expect(
        ProfileService.householdPeopleCount(
          const HouseholdProfile(
            adults: 2,
            elderly: 1,
            children: 3,
            disabled: 1,
          ),
        ),
        6,
      );
    });

    test('uses disabled only when no age group is filled in', () {
      expect(
        ProfileService.householdPeopleCount(
          const HouseholdProfile(disabled: 2),
        ),
        2,
      );
      expect(ProfileService.householdPeopleCount(const HouseholdProfile()), 0);
    });
  });
}
