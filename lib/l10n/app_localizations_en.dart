// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'ResQFlood';

  @override
  String get welcomeTagline => 'Flood help when you need it';

  @override
  String get signUp => 'Sign Up';

  @override
  String get signIn => 'Sign In';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileBasicInfoTitle => 'Basic information';

  @override
  String get profileFullNameLabel => 'Full name';

  @override
  String get profilePhoneLabel => 'Phone number';

  @override
  String get profilePhoneHint => 'e.g. 012-345 6789';

  @override
  String get profilePhoneNote =>
      'Rescuers use this number to contact you. Your sign-in number does not change.';

  @override
  String get profileAddressLabel => 'Home address';

  @override
  String get profileLanguageLabel => 'Language';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageMalay => 'Bahasa Melayu';

  @override
  String get profileLanguageChanged =>
      'Language changed. Tap Save Profile to keep it on your account.';

  @override
  String get profileLanguageStoreFailed =>
      'The language could not be stored on this phone. Please try again.';

  @override
  String get profileSaveButton => 'Save Profile';

  @override
  String get profileSaving => 'Saving...';

  @override
  String get profileSaveSuccess => 'Profile saved successfully.';

  @override
  String get profileSaveError =>
      'Could not save your profile. Check your connection and try again.';

  @override
  String get profileLoadError =>
      'Could not load your profile. Check your connection and try again.';

  @override
  String get profileNotFound => 'No profile was found for this account.';

  @override
  String get profileRetry => 'Retry';

  @override
  String get profileFixErrors => 'Please fix the highlighted fields.';

  @override
  String get validationNameRequired => 'Please enter your full name.';

  @override
  String get validationNameLength => 'Name must be 2 to 100 characters.';

  @override
  String get validationPhoneInvalid =>
      'Enter a valid Malaysian mobile number (e.g. 012-345 6789).';

  @override
  String get validationAddressRequired => 'Please enter your home address.';

  @override
  String get validationAddressLength => 'Address must be 5 to 300 characters.';

  @override
  String get validationLanguageInvalid => 'Choose English or Bahasa Melayu.';

  @override
  String get validationNotesTooLong =>
      'Medical and mobility notes must be 500 characters or fewer.';

  @override
  String get validationHouseholdEmpty =>
      'Add at least one person to your household.';

  @override
  String get profileHouseholdTitle => 'Household and medical notes';

  @override
  String get householdAdults => 'Adults';

  @override
  String get householdElderly => 'Elderly';

  @override
  String get householdChildren => 'Children';

  @override
  String get householdDisabled => 'Disabled';

  @override
  String get profileMedicalNotes => 'Medical notes';

  @override
  String get profileMobilityNotes => 'Mobility notes';

  @override
  String get profileNoNotes => 'None';

  @override
  String get profileEditHousehold => 'Edit household';

  @override
  String get ppsQrShortcutTitle => 'PPS Registration QR';

  @override
  String get ppsQrShortcutSubtitle =>
      'Show this QR at the relief centre (PPS) to register your household.';

  @override
  String get signOutTitle => 'Sign out';

  @override
  String get signOutConfirmTitle => 'Sign out?';

  @override
  String get signOutConfirmBody =>
      'You will need your phone number and an OTP to sign in again. Unsent SOS requests stay saved for the original resident account.';

  @override
  String get signOutCancel => 'Cancel';

  @override
  String get signOutFailed => 'Sign out could not finish. Please retry.';

  @override
  String get signInRequired => 'Please sign in first.';

  @override
  String get householdEditTitle => 'Edit household';

  @override
  String get householdEditIntro =>
      'Keep your household, medical and mobility details up to date. Your SOS form shows them so you can send the right number of people.';

  @override
  String get householdSaveButton => 'Save household';

  @override
  String get householdSaveSuccess => 'Household saved successfully.';

  @override
  String get householdSaveError =>
      'Could not save your household. Check your connection and try again.';

  @override
  String get sosProfileCardTitle => 'From your profile';

  @override
  String sosHouseholdPeople(int count) {
    return 'Household: $count people';
  }

  @override
  String sosUseHouseholdCount(int count) {
    return 'Use $count as number of people';
  }

  @override
  String get emergencyHelplinesTitle => 'Flood Emergency Helplines';

  @override
  String get emergencyHelplinesSubtitle =>
      'NADMA, Bomba, APM, medical & district control (offline)';
}
