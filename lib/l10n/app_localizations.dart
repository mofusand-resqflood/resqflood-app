import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ms.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ms'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'ResQFlood'**
  String get appTitle;

  /// No description provided for @welcomeTagline.
  ///
  /// In en, this message translates to:
  /// **'Flood help when you need it'**
  String get welcomeTagline;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get signUp;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @profileBasicInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Basic information'**
  String get profileBasicInfoTitle;

  /// No description provided for @profileFullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get profileFullNameLabel;

  /// No description provided for @profilePhoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get profilePhoneLabel;

  /// No description provided for @profilePhoneHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 012-345 6789'**
  String get profilePhoneHint;

  /// No description provided for @profilePhoneNote.
  ///
  /// In en, this message translates to:
  /// **'Rescuers use this number to contact you. Your sign-in number does not change.'**
  String get profilePhoneNote;

  /// No description provided for @profileAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Home address'**
  String get profileAddressLabel;

  /// No description provided for @profileLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get profileLanguageLabel;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageMalay.
  ///
  /// In en, this message translates to:
  /// **'Bahasa Melayu'**
  String get languageMalay;

  /// No description provided for @profileLanguageChanged.
  ///
  /// In en, this message translates to:
  /// **'Language changed. Tap Save Profile to keep it on your account.'**
  String get profileLanguageChanged;

  /// No description provided for @profileLanguageStoreFailed.
  ///
  /// In en, this message translates to:
  /// **'The language could not be stored on this phone. Please try again.'**
  String get profileLanguageStoreFailed;

  /// No description provided for @profileSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save Profile'**
  String get profileSaveButton;

  /// No description provided for @profileSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get profileSaving;

  /// No description provided for @profileSaveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Profile saved successfully.'**
  String get profileSaveSuccess;

  /// No description provided for @profileSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save your profile. Check your connection and try again.'**
  String get profileSaveError;

  /// No description provided for @profileLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load your profile. Check your connection and try again.'**
  String get profileLoadError;

  /// No description provided for @profileNotFound.
  ///
  /// In en, this message translates to:
  /// **'No profile was found for this account.'**
  String get profileNotFound;

  /// No description provided for @profileRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get profileRetry;

  /// No description provided for @profileFixErrors.
  ///
  /// In en, this message translates to:
  /// **'Please fix the highlighted fields.'**
  String get profileFixErrors;

  /// No description provided for @validationNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your full name.'**
  String get validationNameRequired;

  /// No description provided for @validationNameLength.
  ///
  /// In en, this message translates to:
  /// **'Name must be 2 to 100 characters.'**
  String get validationNameLength;

  /// No description provided for @validationPhoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Malaysian mobile number (e.g. 012-345 6789).'**
  String get validationPhoneInvalid;

  /// No description provided for @validationAddressRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your home address.'**
  String get validationAddressRequired;

  /// No description provided for @validationAddressLength.
  ///
  /// In en, this message translates to:
  /// **'Address must be 5 to 300 characters.'**
  String get validationAddressLength;

  /// No description provided for @validationLanguageInvalid.
  ///
  /// In en, this message translates to:
  /// **'Choose English or Bahasa Melayu.'**
  String get validationLanguageInvalid;

  /// No description provided for @validationNotesTooLong.
  ///
  /// In en, this message translates to:
  /// **'Medical and mobility notes must be 500 characters or fewer.'**
  String get validationNotesTooLong;

  /// No description provided for @validationHouseholdEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add at least one person to your household.'**
  String get validationHouseholdEmpty;

  /// No description provided for @profileHouseholdTitle.
  ///
  /// In en, this message translates to:
  /// **'Household and medical notes'**
  String get profileHouseholdTitle;

  /// No description provided for @householdAdults.
  ///
  /// In en, this message translates to:
  /// **'Adults'**
  String get householdAdults;

  /// No description provided for @householdElderly.
  ///
  /// In en, this message translates to:
  /// **'Elderly'**
  String get householdElderly;

  /// No description provided for @householdChildren.
  ///
  /// In en, this message translates to:
  /// **'Children'**
  String get householdChildren;

  /// No description provided for @householdDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get householdDisabled;

  /// No description provided for @profileMedicalNotes.
  ///
  /// In en, this message translates to:
  /// **'Medical notes'**
  String get profileMedicalNotes;

  /// No description provided for @profileMobilityNotes.
  ///
  /// In en, this message translates to:
  /// **'Mobility notes'**
  String get profileMobilityNotes;

  /// No description provided for @profileNoNotes.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get profileNoNotes;

  /// No description provided for @profileEditHousehold.
  ///
  /// In en, this message translates to:
  /// **'Edit household'**
  String get profileEditHousehold;

  /// No description provided for @ppsQrShortcutTitle.
  ///
  /// In en, this message translates to:
  /// **'PPS Registration QR'**
  String get ppsQrShortcutTitle;

  /// No description provided for @ppsQrShortcutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show this QR at the relief centre (PPS) to register your household.'**
  String get ppsQrShortcutSubtitle;

  /// No description provided for @signOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOutTitle;

  /// No description provided for @signOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get signOutConfirmTitle;

  /// No description provided for @signOutConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'You will need your phone number and an OTP to sign in again. Unsent SOS requests stay saved for the original resident account.'**
  String get signOutConfirmBody;

  /// No description provided for @signOutCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get signOutCancel;

  /// No description provided for @signOutFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign out could not finish. Please retry.'**
  String get signOutFailed;

  /// No description provided for @signInRequired.
  ///
  /// In en, this message translates to:
  /// **'Please sign in first.'**
  String get signInRequired;

  /// No description provided for @householdEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit household'**
  String get householdEditTitle;

  /// No description provided for @householdEditIntro.
  ///
  /// In en, this message translates to:
  /// **'Keep your household, medical and mobility details up to date. Your SOS form shows them so you can send the right number of people.'**
  String get householdEditIntro;

  /// No description provided for @householdSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save household'**
  String get householdSaveButton;

  /// No description provided for @householdSaveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Household saved successfully.'**
  String get householdSaveSuccess;

  /// No description provided for @householdSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save your household. Check your connection and try again.'**
  String get householdSaveError;

  /// No description provided for @sosProfileCardTitle.
  ///
  /// In en, this message translates to:
  /// **'From your profile'**
  String get sosProfileCardTitle;

  /// No description provided for @sosHouseholdPeople.
  ///
  /// In en, this message translates to:
  /// **'Household: {count} people'**
  String sosHouseholdPeople(int count);

  /// No description provided for @sosUseHouseholdCount.
  ///
  /// In en, this message translates to:
  /// **'Use {count} as number of people'**
  String sosUseHouseholdCount(int count);

  /// No description provided for @emergencyHelplinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Flood Emergency Helplines'**
  String get emergencyHelplinesTitle;

  /// No description provided for @emergencyHelplinesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'NADMA, Bomba, APM, medical & district control (offline)'**
  String get emergencyHelplinesSubtitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ms'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ms':
      return AppLocalizationsMs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
