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

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navNearby.
  ///
  /// In en, this message translates to:
  /// **'Nearby'**
  String get navNearby;

  /// No description provided for @navAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get navAsk;

  /// No description provided for @navSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get navSync;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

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

  /// No description provided for @greeting.
  ///
  /// In en, this message translates to:
  /// **'We\'re here for you'**
  String get greeting;

  /// No description provided for @greetingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stay informed and get help when you need it.'**
  String get greetingSubtitle;

  /// No description provided for @sosButton.
  ///
  /// In en, this message translates to:
  /// **'SOS - REQUEST HELP'**
  String get sosButton;

  /// No description provided for @quickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get quickActions;

  /// No description provided for @actionPhotoDepth.
  ///
  /// In en, this message translates to:
  /// **'Photo depth'**
  String get actionPhotoDepth;

  /// No description provided for @actionPhotoDepthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Report flood depth'**
  String get actionPhotoDepthSubtitle;

  /// No description provided for @actionNearbyShelters.
  ///
  /// In en, this message translates to:
  /// **'Nearby shelters'**
  String get actionNearbyShelters;

  /// No description provided for @actionNearbySheltersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find a safe place'**
  String get actionNearbySheltersSubtitle;

  /// No description provided for @actionReportRoad.
  ///
  /// In en, this message translates to:
  /// **'Report a road'**
  String get actionReportRoad;

  /// No description provided for @actionReportRoadSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Report blocked roads'**
  String get actionReportRoadSubtitle;

  /// No description provided for @actionAskBantu.
  ///
  /// In en, this message translates to:
  /// **'Ask Bantu'**
  String get actionAskBantu;

  /// No description provided for @actionAskBantuSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Get emergency guidance'**
  String get actionAskBantuSubtitle;

  /// No description provided for @nonCriticalHint.
  ///
  /// In en, this message translates to:
  /// **'If the situation is not critical, please proceed to your nearest PPS (temporary relief centre).'**
  String get nonCriticalHint;

  /// No description provided for @checkingConnection.
  ///
  /// In en, this message translates to:
  /// **'Checking connection...'**
  String get checkingConnection;

  /// No description provided for @itemsWaitingToSend.
  ///
  /// In en, this message translates to:
  /// **'{count} items waiting to send'**
  String itemsWaitingToSend(int count);

  /// No description provided for @noAnnouncements.
  ///
  /// In en, this message translates to:
  /// **'No announcements available.'**
  String get noAnnouncements;

  /// No description provided for @unableToLoadAnnouncements.
  ///
  /// In en, this message translates to:
  /// **'Unable to load announcements.'**
  String get unableToLoadAnnouncements;

  /// No description provided for @showingLastSavedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Showing the last saved announcement. Connect to the internet to receive updates.'**
  String get showingLastSavedAnnouncement;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @activeEmergencyRequest.
  ///
  /// In en, this message translates to:
  /// **'Active emergency request'**
  String get activeEmergencyRequest;

  /// No description provided for @lastKnownEta.
  ///
  /// In en, this message translates to:
  /// **'Last-known ETA: {eta}'**
  String lastKnownEta(String eta);

  /// No description provided for @lastSavedTracking.
  ///
  /// In en, this message translates to:
  /// **'Showing last saved tracking information. Live updates are temporarily unavailable.'**
  String get lastSavedTracking;

  /// No description provided for @smsUpdate.
  ///
  /// In en, this message translates to:
  /// **'SMS update'**
  String get smsUpdate;

  /// No description provided for @viewRequest.
  ///
  /// In en, this message translates to:
  /// **'View request'**
  String get viewRequest;

  /// No description provided for @statusOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get statusOnline;

  /// No description provided for @statusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get statusOffline;

  /// No description provided for @noItemsWaiting.
  ///
  /// In en, this message translates to:
  /// **'No items waiting to send'**
  String get noItemsWaiting;

  /// No description provided for @lastSync.
  ///
  /// In en, this message translates to:
  /// **'Last sync: {time}'**
  String lastSync(String time);

  /// No description provided for @allDataSynced.
  ///
  /// In en, this message translates to:
  /// **'All data synced'**
  String get allDataSynced;

  /// No description provided for @itemsWaitingToSync.
  ///
  /// In en, this message translates to:
  /// **'{count} item(s) waiting to sync'**
  String itemsWaitingToSync(int count);

  /// No description provided for @offlineModeCached.
  ///
  /// In en, this message translates to:
  /// **'Offline Mode - Showing Cached Cases'**
  String get offlineModeCached;

  /// No description provided for @fromCoordinators.
  ///
  /// In en, this message translates to:
  /// **'From Coordinators'**
  String get fromCoordinators;

  /// No description provided for @announcementOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get announcementOffline;

  /// No description provided for @nearbyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nearby'**
  String get nearbyTitle;

  /// No description provided for @openShelters.
  ///
  /// In en, this message translates to:
  /// **'Open Shelters'**
  String get openShelters;

  /// No description provided for @freePlaces.
  ///
  /// In en, this message translates to:
  /// **'{count} free places'**
  String freePlaces(int count);

  /// No description provided for @distanceKm.
  ///
  /// In en, this message translates to:
  /// **'{distance} km away'**
  String distanceKm(String distance);

  /// No description provided for @noOpenShelters.
  ///
  /// In en, this message translates to:
  /// **'No open shelters found nearby.'**
  String get noOpenShelters;

  /// No description provided for @blockedRoads.
  ///
  /// In en, this message translates to:
  /// **'Blocked Roads'**
  String get blockedRoads;

  /// No description provided for @noBlockedRoads.
  ///
  /// In en, this message translates to:
  /// **'No blocked roads reported recently.'**
  String get noBlockedRoads;

  /// No description provided for @verifiedAgo.
  ///
  /// In en, this message translates to:
  /// **'Verified {time}'**
  String verifiedAgo(String time);

  /// No description provided for @reportBlockedRoad.
  ///
  /// In en, this message translates to:
  /// **'Report a Blocked Road'**
  String get reportBlockedRoad;

  /// No description provided for @reportBlockedRoadTitle.
  ///
  /// In en, this message translates to:
  /// **'Report a Blocked Road'**
  String get reportBlockedRoadTitle;

  /// No description provided for @locationCaptured.
  ///
  /// In en, this message translates to:
  /// **'Location captured: {lat}, {lng}'**
  String locationCaptured(String lat, String lng);

  /// No description provided for @fetchingGps.
  ///
  /// In en, this message translates to:
  /// **'Fetching GPS location...'**
  String get fetchingGps;

  /// No description provided for @locationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Location not available'**
  String get locationUnavailable;

  /// No description provided for @roadNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Road Name *'**
  String get roadNameLabel;

  /// No description provided for @roadNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Jalan Kebun'**
  String get roadNameHint;

  /// No description provided for @additionalNotes.
  ///
  /// In en, this message translates to:
  /// **'Additional Notes'**
  String get additionalNotes;

  /// No description provided for @additionalNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Flood water 1m high, tree fallen'**
  String get additionalNotesHint;

  /// No description provided for @takePhotoOptional.
  ///
  /// In en, this message translates to:
  /// **'Take a Photo (Optional)'**
  String get takePhotoOptional;

  /// No description provided for @photoAttached.
  ///
  /// In en, this message translates to:
  /// **'Photo Attached'**
  String get photoAttached;

  /// No description provided for @submitReport.
  ///
  /// In en, this message translates to:
  /// **'Submit Report'**
  String get submitReport;

  /// No description provided for @roadNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a road name.'**
  String get roadNameRequired;

  /// No description provided for @waitingForGps.
  ///
  /// In en, this message translates to:
  /// **'Waiting for GPS location... Please try again.'**
  String get waitingForGps;

  /// No description provided for @reportSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Report submitted successfully!'**
  String get reportSubmitted;

  /// No description provided for @reportSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline: Report saved locally and will sync later.'**
  String get reportSavedOffline;

  /// No description provided for @emergencyGuidesTitle.
  ///
  /// In en, this message translates to:
  /// **'Emergency Guides'**
  String get emergencyGuidesTitle;

  /// No description provided for @availableOffline.
  ///
  /// In en, this message translates to:
  /// **'Available Offline'**
  String get availableOffline;

  /// No description provided for @guideDetails.
  ///
  /// In en, this message translates to:
  /// **'Guide Details'**
  String get guideDetails;

  /// No description provided for @availableOfflineBadge.
  ///
  /// In en, this message translates to:
  /// **'Available offline'**
  String get availableOfflineBadge;

  /// No description provided for @noTopicsFound.
  ///
  /// In en, this message translates to:
  /// **'No topics found.'**
  String get noTopicsFound;

  /// No description provided for @topicFoodSafetyTitle.
  ///
  /// In en, this message translates to:
  /// **'Food Safety During Floods'**
  String get topicFoodSafetyTitle;

  /// No description provided for @topicFoodSafetyContent.
  ///
  /// In en, this message translates to:
  /// **'1. Throw away any food that has come into contact with floodwater.\n2. Wash all cans and packages with soap and clean water before opening.\n3. Cook food thoroughly and eat it while it is still hot.\n4. Boil water before drinking if bottled water is unavailable.\n5. Keep food covered to prevent contamination.'**
  String get topicFoodSafetyContent;

  /// No description provided for @topicFirstAidTitle.
  ///
  /// In en, this message translates to:
  /// **'Basic First Aid'**
  String get topicFirstAidTitle;

  /// No description provided for @topicFirstAidContent.
  ///
  /// In en, this message translates to:
  /// **'1. Ensure the scene is safe before helping.\n2. Check for responsiveness and breathing.\n3. If not breathing, call emergency services and begin CPR if trained.\n4. Stop bleeding by applying firm pressure with a clean cloth.\n5. Keep the injured person warm and calm.'**
  String get topicFirstAidContent;

  /// No description provided for @topicPetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pets During Evacuation'**
  String get topicPetsTitle;

  /// No description provided for @topicPetsContent.
  ///
  /// In en, this message translates to:
  /// **'1. Do not leave pets behind if you evacuate.\n2. Bring a pet carrier, leash, and food.\n3. Not all shelters accept pets, so check in advance.\n4. Keep pets away from floodwater as it may contain harmful bacteria.\n5. Ensure pets have identification tags.'**
  String get topicPetsContent;

  /// No description provided for @topicEvacuationTitle.
  ///
  /// In en, this message translates to:
  /// **'Evacuation Guide'**
  String get topicEvacuationTitle;

  /// No description provided for @topicEvacuationContent.
  ///
  /// In en, this message translates to:
  /// **'1. Listen to official announcements and alerts.\n2. Prepare a \'Go-Bag\' with essentials (ID, meds, money, water).\n3. Turn off electricity and gas before leaving.\n4. Do not walk or drive through floodwater.\n5. Follow designated evacuation routes to the nearest shelter.'**
  String get topicEvacuationContent;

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

  /// No description provided for @profileDownloadMyAreaTitle.
  ///
  /// In en, this message translates to:
  /// **'Download my area'**
  String get profileDownloadMyAreaTitle;

  /// No description provided for @profileDownloadMyAreaSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save map, shelters and safety tips for offline use'**
  String get profileDownloadMyAreaSubtitle;

  /// No description provided for @profileEmergencyContactsTitle.
  ///
  /// In en, this message translates to:
  /// **'Emergency contacts'**
  String get profileEmergencyContactsTitle;

  /// No description provided for @profileEmergencyContactsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add, edit or delete people to contact'**
  String get profileEmergencyContactsSubtitle;

  /// No description provided for @profileAccessibilityTitle.
  ///
  /// In en, this message translates to:
  /// **'Accessibility & privacy'**
  String get profileAccessibilityTitle;

  /// No description provided for @profileAccessibilitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Text size, voice help and location sharing'**
  String get profileAccessibilitySubtitle;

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

  /// No description provided for @commonTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get commonTryAgain;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @commonYourLocation.
  ///
  /// In en, this message translates to:
  /// **'Your location'**
  String get commonYourLocation;

  /// No description provided for @commonRescueTeam.
  ///
  /// In en, this message translates to:
  /// **'Rescue team'**
  String get commonRescueTeam;

  /// No description provided for @commonCaseId.
  ///
  /// In en, this message translates to:
  /// **'Case ID'**
  String get commonCaseId;

  /// No description provided for @commonLocationOff.
  ///
  /// In en, this message translates to:
  /// **'Location Sharing is off'**
  String get commonLocationOff;

  /// No description provided for @commonOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get commonOpenSettings;

  /// No description provided for @commonPleaseSignIn.
  ///
  /// In en, this message translates to:
  /// **'Please sign in first.'**
  String get commonPleaseSignIn;

  /// No description provided for @welcomeShelterManagerLogin.
  ///
  /// In en, this message translates to:
  /// **'Shelter Manager Login'**
  String get welcomeShelterManagerLogin;

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get signInTitle;

  /// No description provided for @signInIntro.
  ///
  /// In en, this message translates to:
  /// **'Enter your registered +60 mobile number to receive a 6-digit login code.'**
  String get signInIntro;

  /// No description provided for @authPhoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone Number *'**
  String get authPhoneLabel;

  /// No description provided for @signInNoAccount.
  ///
  /// In en, this message translates to:
  /// **'No account was found for this phone number. Please sign up first.'**
  String get signInNoAccount;

  /// No description provided for @signInSignUpLink.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signInSignUpLink;

  /// No description provided for @authSendCode.
  ///
  /// In en, this message translates to:
  /// **'Send Verification Code'**
  String get authSendCode;

  /// No description provided for @authSendCodeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send OTP: {error}'**
  String authSendCodeFailed(String error);

  /// No description provided for @signUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Resident Account'**
  String get signUpTitle;

  /// No description provided for @signUpIntro.
  ///
  /// In en, this message translates to:
  /// **'Enter your details below. We will send a 6-digit SMS code to verify your +60 number.'**
  String get signUpIntro;

  /// No description provided for @signUpFullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full Name *'**
  String get signUpFullNameLabel;

  /// No description provided for @signUpFullNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Ahmad bin Abdullah'**
  String get signUpFullNameHint;

  /// No description provided for @signUpAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Home Address *'**
  String get signUpAddressLabel;

  /// No description provided for @signUpAddressHint.
  ///
  /// In en, this message translates to:
  /// **'No. 12, Jalan Kempas, 81200 Johor Bahru, Johor'**
  String get signUpAddressHint;

  /// No description provided for @signUpNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Full name is required'**
  String get signUpNameRequired;

  /// No description provided for @signUpNameTooShort.
  ///
  /// In en, this message translates to:
  /// **'Full name must be at least 3 characters'**
  String get signUpNameTooShort;

  /// No description provided for @signUpAddressRequired.
  ///
  /// In en, this message translates to:
  /// **'Home address is required'**
  String get signUpAddressRequired;

  /// No description provided for @signUpAddressIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Please enter a complete home address'**
  String get signUpAddressIncomplete;

  /// No description provided for @otpTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify Phone Number'**
  String get otpTitle;

  /// No description provided for @otpHeading.
  ///
  /// In en, this message translates to:
  /// **'Enter Verification Code'**
  String get otpHeading;

  /// No description provided for @otpInstruction.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit SMS code sent to {phone}'**
  String otpInstruction(String phone);

  /// No description provided for @otpEnterCode.
  ///
  /// In en, this message translates to:
  /// **'Please enter the 6-digit OTP code'**
  String get otpEnterCode;

  /// No description provided for @otpVerifyDashboard.
  ///
  /// In en, this message translates to:
  /// **'Verify and Enter Dashboard'**
  String get otpVerifyDashboard;

  /// No description provided for @otpVerifyContinue.
  ///
  /// In en, this message translates to:
  /// **'Verify & Continue'**
  String get otpVerifyContinue;

  /// No description provided for @otpResending.
  ///
  /// In en, this message translates to:
  /// **'Resending code...'**
  String get otpResending;

  /// No description provided for @otpResendIn.
  ///
  /// In en, this message translates to:
  /// **'Resend code in {seconds}s'**
  String otpResendIn(String seconds);

  /// No description provided for @otpResendPrompt.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t receive a code? Resend OTP'**
  String get otpResendPrompt;

  /// No description provided for @otpCodeSent.
  ///
  /// In en, this message translates to:
  /// **'New verification code sent to {phone}'**
  String otpCodeSent(String phone);

  /// No description provided for @otpResendFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to resend OTP: {error}'**
  String otpResendFailed(String error);

  /// No description provided for @otpVerifyFailed.
  ///
  /// In en, this message translates to:
  /// **'Verification failed: {error}'**
  String otpVerifyFailed(String error);

  /// No description provided for @otpSaveDetailsFailed.
  ///
  /// In en, this message translates to:
  /// **'Your account was verified, but we couldn\'t save your details. Please try signing up again.'**
  String get otpSaveDetailsFailed;

  /// No description provided for @hhProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Your household'**
  String get hhProfileTitle;

  /// No description provided for @hhProfileIntro.
  ///
  /// In en, this message translates to:
  /// **'Tell us about the people in your household so we can better understand your assistance needs.'**
  String get hhProfileIntro;

  /// No description provided for @hhProfileMattersTitle.
  ///
  /// In en, this message translates to:
  /// **'Your information matters'**
  String get hhProfileMattersTitle;

  /// No description provided for @hhProfileMattersBody.
  ///
  /// In en, this message translates to:
  /// **'Your household information can help responders understand your assistance during a flood emergency.'**
  String get hhProfileMattersBody;

  /// No description provided for @hhProfileSignInNotice.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to save your household profile. Your current form details will remain available while you stay on this screen.'**
  String get hhProfileSignInNotice;

  /// No description provided for @hhProfileSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save Household Profile'**
  String get hhProfileSaveButton;

  /// No description provided for @hhProfileSaved.
  ///
  /// In en, this message translates to:
  /// **'Household profile saved successfully!'**
  String get hhProfileSaved;

  /// No description provided for @hhProfileSignInBeforeSave.
  ///
  /// In en, this message translates to:
  /// **'Please sign in before saving your household profile.'**
  String get hhProfileSignInBeforeSave;

  /// No description provided for @hhProfileLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load household profile: {error}'**
  String hhProfileLoadFailed(String error);

  /// No description provided for @hhProfileSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save household profile: {error}'**
  String hhProfileSaveFailed(String error);

  /// No description provided for @hhFormMembersTitle.
  ///
  /// In en, this message translates to:
  /// **'Household Members'**
  String get hhFormMembersTitle;

  /// No description provided for @hhFormMembersQuestion.
  ///
  /// In en, this message translates to:
  /// **'How many people belong to each group?'**
  String get hhFormMembersQuestion;

  /// No description provided for @hhFormAdultsRange.
  ///
  /// In en, this message translates to:
  /// **'Age 18–59'**
  String get hhFormAdultsRange;

  /// No description provided for @hhFormElderlyRange.
  ///
  /// In en, this message translates to:
  /// **'Age 60 and above'**
  String get hhFormElderlyRange;

  /// No description provided for @hhFormChildrenRange.
  ///
  /// In en, this message translates to:
  /// **'Below age 18'**
  String get hhFormChildrenRange;

  /// No description provided for @hhFormDisabledRange.
  ///
  /// In en, this message translates to:
  /// **'People requiring additional support'**
  String get hhFormDisabledRange;

  /// No description provided for @hhFormMedicalTitle.
  ///
  /// In en, this message translates to:
  /// **'Medical Notes'**
  String get hhFormMedicalTitle;

  /// No description provided for @hhFormMedicalHelp.
  ///
  /// In en, this message translates to:
  /// **'Include medical conditions, allergies, or medication needs.'**
  String get hhFormMedicalHelp;

  /// No description provided for @hhFormMedicalHint.
  ///
  /// In en, this message translates to:
  /// **'Enter medical information here...'**
  String get hhFormMedicalHint;

  /// No description provided for @hhFormMobilityTitle.
  ///
  /// In en, this message translates to:
  /// **'Mobility Notes'**
  String get hhFormMobilityTitle;

  /// No description provided for @hhFormMobilityHelp.
  ///
  /// In en, this message translates to:
  /// **'Include mobility difficulties or special assistance requirements.'**
  String get hhFormMobilityHelp;

  /// No description provided for @hhFormMobilityHint.
  ///
  /// In en, this message translates to:
  /// **'Enter mobility information here...'**
  String get hhFormMobilityHint;

  /// No description provided for @dashNonCriticalHint.
  ///
  /// In en, this message translates to:
  /// **'If the situation is not critical, please proceed to your nearest PPS (temporary relief centre).'**
  String get dashNonCriticalHint;

  /// No description provided for @dashAnnouncementsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No announcements available yet.'**
  String get dashAnnouncementsEmpty;

  /// No description provided for @dashAnnouncementsSavedNotice.
  ///
  /// In en, this message translates to:
  /// **'Showing the last saved announcement. Connect to the internet to receive updates.'**
  String get dashAnnouncementsSavedNotice;

  /// No description provided for @dashItemsWaitingBanner.
  ///
  /// In en, this message translates to:
  /// **'{count} items waiting to send'**
  String dashItemsWaitingBanner(int count);

  /// No description provided for @nearbyNoSheltersOffline.
  ///
  /// In en, this message translates to:
  /// **'No shelters available offline.'**
  String get nearbyNoSheltersOffline;

  /// No description provided for @nearbyBlockedRoadsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to load blocked roads. Please try again later.'**
  String get nearbyBlockedRoadsLoadFailed;

  /// No description provided for @nearbyNoVerifiedBlockedRoads.
  ///
  /// In en, this message translates to:
  /// **'No verified blocked roads available.'**
  String get nearbyNoVerifiedBlockedRoads;

  /// No description provided for @nearbyVerificationTimeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Verification time unavailable'**
  String get nearbyVerificationTimeUnavailable;

  /// No description provided for @nearbyVerifiedAt.
  ///
  /// In en, this message translates to:
  /// **'Verified: {time} (local time)'**
  String nearbyVerifiedAt(String time);

  /// No description provided for @nearbyKmAway.
  ///
  /// In en, this message translates to:
  /// **'{distance} km away'**
  String nearbyKmAway(String distance);

  /// No description provided for @nearbyFreePlaces.
  ///
  /// In en, this message translates to:
  /// **'{count} free places'**
  String nearbyFreePlaces(int count);

  /// No description provided for @reportLocationServicesOff.
  ///
  /// In en, this message translates to:
  /// **'Location services are disabled.'**
  String get reportLocationServicesOff;

  /// No description provided for @reportLocationPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Location permissions denied.'**
  String get reportLocationPermissionDenied;

  /// No description provided for @reportLocationFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not get location: {error}'**
  String reportLocationFailed(String error);

  /// No description provided for @reportSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Sign in again to report a blocked road.'**
  String get reportSignInAgain;

  /// No description provided for @reportPhotoNotSent.
  ///
  /// In en, this message translates to:
  /// **' The photo could not be sent.'**
  String get reportPhotoNotSent;

  /// No description provided for @reportSubmittedPending.
  ///
  /// In en, this message translates to:
  /// **'Report submitted. It is pending verification.{photoNote}'**
  String reportSubmittedPending(String photoNote);

  /// No description provided for @reportNotAccepted.
  ///
  /// In en, this message translates to:
  /// **'Report was not accepted: {message}'**
  String reportNotAccepted(String message);

  /// No description provided for @reportSavedOfflineNote.
  ///
  /// In en, this message translates to:
  /// **'Offline: Report saved locally and will sync later.{photoNote}'**
  String reportSavedOfflineNote(String photoNote);

  /// No description provided for @reportSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save report: {error}'**
  String reportSaveFailed(String error);

  /// No description provided for @routeTitle.
  ///
  /// In en, this message translates to:
  /// **'Safest Evacuation Route'**
  String get routeTitle;

  /// No description provided for @routeRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh route'**
  String get routeRefresh;

  /// No description provided for @routeNoOpenShelters.
  ///
  /// In en, this message translates to:
  /// **'No open shelters available to route to.'**
  String get routeNoOpenShelters;

  /// No description provided for @routeComputeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not compute route: {error}'**
  String routeComputeFailed(String error);

  /// No description provided for @routeOpenMapsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open Google Maps.'**
  String get routeOpenMapsFailed;

  /// No description provided for @routeTo.
  ///
  /// In en, this message translates to:
  /// **'To: {name}'**
  String routeTo(String name);

  /// No description provided for @routeDefaultStartNotice.
  ///
  /// In en, this message translates to:
  /// **'Your location is unavailable, so this route starts from a default point. Turn on location and refresh.'**
  String get routeDefaultStartNotice;

  /// No description provided for @routeOfflineFallback.
  ///
  /// In en, this message translates to:
  /// **'Offline fallback: showing straight-line distance. Verify road conditions as you travel.'**
  String get routeOfflineFallback;

  /// No description provided for @routeNoClearDetour.
  ///
  /// In en, this message translates to:
  /// **'No fully clear detour found. Route passes near {roads}.'**
  String routeNoClearDetour(String roads);

  /// No description provided for @routeAvoiding.
  ///
  /// In en, this message translates to:
  /// **'Avoiding blocked road(s): {roads}.'**
  String routeAvoiding(String roads);

  /// No description provided for @routeNoBlockedRoads.
  ///
  /// In en, this message translates to:
  /// **'No reported blocked roads along this route.'**
  String get routeNoBlockedRoads;

  /// No description provided for @routeOpenInMaps.
  ///
  /// In en, this message translates to:
  /// **'Open in Google Maps'**
  String get routeOpenInMaps;

  /// No description provided for @a11yHeading.
  ///
  /// In en, this message translates to:
  /// **'Make ResQFlood easier to use'**
  String get a11yHeading;

  /// No description provided for @a11yIntro.
  ///
  /// In en, this message translates to:
  /// **'Adjust text size, enable spoken assistance, and control whether your location can be shared.'**
  String get a11yIntro;

  /// No description provided for @a11yLargeText.
  ///
  /// In en, this message translates to:
  /// **'Large Text'**
  String get a11yLargeText;

  /// No description provided for @a11yLargeTextSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Increase text size throughout the app.'**
  String get a11yLargeTextSubtitle;

  /// No description provided for @a11yVoiceHelp.
  ///
  /// In en, this message translates to:
  /// **'Voice Help'**
  String get a11yVoiceHelp;

  /// No description provided for @a11yVoiceHelpSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enable spoken assistance and instructions.'**
  String get a11yVoiceHelpSubtitle;

  /// No description provided for @a11yVoiceWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to ResQFlood. Voice help is enabled.'**
  String get a11yVoiceWelcome;

  /// No description provided for @a11yTestVoice.
  ///
  /// In en, this message translates to:
  /// **'Test voice help'**
  String get a11yTestVoice;

  /// No description provided for @a11yLocationSharing.
  ///
  /// In en, this message translates to:
  /// **'Location Sharing'**
  String get a11yLocationSharing;

  /// No description provided for @a11yLocationSharingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Allow your location to be included in share links.'**
  String get a11yLocationSharingSubtitle;

  /// No description provided for @a11yLocationSharingOffNote.
  ///
  /// In en, this message translates to:
  /// **'When Location Sharing is off, your location will not be included when creating a share link.'**
  String get a11yLocationSharingOffNote;

  /// No description provided for @a11ySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to save this setting. Please try again.'**
  String get a11ySaveFailed;

  /// No description provided for @contactsTitle.
  ///
  /// In en, this message translates to:
  /// **'Emergency contacts'**
  String get contactsTitle;

  /// No description provided for @contactsIntro.
  ///
  /// In en, this message translates to:
  /// **'People we should contact about you during a flood emergency.'**
  String get contactsIntro;

  /// No description provided for @contactsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add contact'**
  String get contactsAdd;

  /// No description provided for @contactsEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit contact'**
  String get contactsEditTitle;

  /// No description provided for @contactsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No emergency contacts yet.\nTap \"Add contact\" to add one.'**
  String get contactsEmpty;

  /// No description provided for @contactsMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get contactsMoreOptions;

  /// No description provided for @contactsRelationshipOptional.
  ///
  /// In en, this message translates to:
  /// **'Relationship (optional)'**
  String get contactsRelationshipOptional;

  /// No description provided for @contactsOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'Showing your saved copy'**
  String get contactsOfflineTitle;

  /// No description provided for @contactsOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'You seem to be offline. Pull down to refresh. Changes need an internet connection.'**
  String get contactsOfflineBody;

  /// No description provided for @contactsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your emergency contacts. Check your internet connection and try again.'**
  String get contactsLoadFailed;

  /// No description provided for @contactsDuplicatePhone.
  ///
  /// In en, this message translates to:
  /// **'This phone number is already in your contacts.'**
  String get contactsDuplicatePhone;

  /// No description provided for @contactsSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to manage emergency contacts.'**
  String get contactsSignInRequired;

  /// No description provided for @contactsAdded.
  ///
  /// In en, this message translates to:
  /// **'{name} added.'**
  String contactsAdded(String name);

  /// No description provided for @contactsUpdated.
  ///
  /// In en, this message translates to:
  /// **'{name} updated.'**
  String contactsUpdated(String name);

  /// No description provided for @contactsDeleted.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted.'**
  String contactsDeleted(String name);

  /// No description provided for @contactsAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add the contact. Check your internet connection and try again.'**
  String get contactsAddFailed;

  /// No description provided for @contactsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save your changes. Check your internet connection and try again.'**
  String get contactsSaveFailed;

  /// No description provided for @contactsDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the contact. Check your internet connection and try again.'**
  String get contactsDeleteFailed;

  /// No description provided for @contactsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete contact?'**
  String get contactsDeleteTitle;

  /// No description provided for @contactsDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'{name} will be removed from your list.'**
  String contactsDeleteBody(String name);

  /// No description provided for @contactsChosenCount.
  ///
  /// In en, this message translates to:
  /// **'{chosen} of {total} chosen'**
  String contactsChosenCount(int chosen, int total);

  /// No description provided for @contactsChooseAll.
  ///
  /// In en, this message translates to:
  /// **'Choose all'**
  String get contactsChooseAll;

  /// No description provided for @contactsClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get contactsClearAll;

  /// No description provided for @contactsSendSafeCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Send Safe Check-In'**
  String get contactsSendSafeCheckIn;

  /// No description provided for @contactsCheckInHelp.
  ///
  /// In en, this message translates to:
  /// **'Tick the contacts, then send. They get a message that you are safe, with your coordinates. If your battery drops to 10% or lower during an active SOS request, your last known location is sent to all your contacts automatically.'**
  String get contactsCheckInHelp;

  /// No description provided for @contactsChooseFirst.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one contact first.'**
  String get contactsChooseFirst;

  /// No description provided for @contactsCheckInOpened.
  ///
  /// In en, this message translates to:
  /// **'Safe Check-In is ready for {count} contact(s). Press Send in your SMS app.'**
  String contactsCheckInOpened(int count);

  /// No description provided for @contactsCheckInQueued.
  ///
  /// In en, this message translates to:
  /// **'You are offline. Safe Check-In for {count} contact(s) is saved and will open in your SMS app when you are online.'**
  String contactsCheckInQueued(int count);

  /// No description provided for @contactsCheckInSmsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Your SMS app could not open. Safe Check-In is saved and will be tried again.'**
  String get contactsCheckInSmsUnavailable;

  /// No description provided for @contactsCheckInSharingOff.
  ///
  /// In en, this message translates to:
  /// **'Location Sharing is turned off in Settings.'**
  String get contactsCheckInSharingOff;

  /// No description provided for @contactsCheckInNoLocation.
  ///
  /// In en, this message translates to:
  /// **'Could not get your location right now. Try again.'**
  String get contactsCheckInNoLocation;

  /// No description provided for @contactsCheckInFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send your Safe Check-In. Please try again.'**
  String get contactsCheckInFailed;

  /// No description provided for @chatSuggestBleeding.
  ///
  /// In en, this message translates to:
  /// **'How do I stop bleeding?'**
  String get chatSuggestBleeding;

  /// No description provided for @chatSuggestEvacuate.
  ///
  /// In en, this message translates to:
  /// **'When should we evacuate?'**
  String get chatSuggestEvacuate;

  /// No description provided for @chatSuggestFood.
  ///
  /// In en, this message translates to:
  /// **'Is flood food safe?'**
  String get chatSuggestFood;

  /// No description provided for @chatSuggestPets.
  ///
  /// In en, this message translates to:
  /// **'Pet safety during flood'**
  String get chatSuggestPets;

  /// No description provided for @chatSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask flood safety questions grounded in approved emergency procedures.'**
  String get chatSubtitle;

  /// No description provided for @chatAssistantTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Flood Safety Assistant'**
  String get chatAssistantTitle;

  /// No description provided for @chatAssistantIntro.
  ///
  /// In en, this message translates to:
  /// **'Ask in English or Bahasa Melayu about first aid, evacuation, food & water safety, or pets.'**
  String get chatAssistantIntro;

  /// No description provided for @chatChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking approved procedures...'**
  String get chatChecking;

  /// No description provided for @chatOpenSavedTopics.
  ///
  /// In en, this message translates to:
  /// **'Open Saved Topics'**
  String get chatOpenSavedTopics;

  /// No description provided for @chatInputHint.
  ///
  /// In en, this message translates to:
  /// **'Ask in English or Bahasa Melayu...'**
  String get chatInputHint;

  /// No description provided for @chatTabTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask ResQFlood'**
  String get chatTabTitle;

  /// No description provided for @chatSavedTopics.
  ///
  /// In en, this message translates to:
  /// **'Saved Topics'**
  String get chatSavedTopics;

  /// No description provided for @chatAskAi.
  ///
  /// In en, this message translates to:
  /// **'Ask the AI'**
  String get chatAskAi;

  /// No description provided for @chatOfflineMode.
  ///
  /// In en, this message translates to:
  /// **'Offline Mode'**
  String get chatOfflineMode;

  /// No description provided for @chatApprovedGuide.
  ///
  /// In en, this message translates to:
  /// **'Approved Guide: {topic}'**
  String chatApprovedGuide(String topic);

  /// No description provided for @chatErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {error}'**
  String chatErrorGeneric(String error);

  /// No description provided for @syncTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync Status'**
  String get syncTitle;

  /// No description provided for @syncAllCaughtUp.
  ///
  /// In en, this message translates to:
  /// **'All caught up'**
  String get syncAllCaughtUp;

  /// No description provided for @syncItemsWaiting.
  ///
  /// In en, this message translates to:
  /// **'{count} item(s) waiting to send'**
  String syncItemsWaiting(int count);

  /// No description provided for @syncWillSendWhenOnline.
  ///
  /// In en, this message translates to:
  /// **'Your saved submissions will be sent when a connection is available.'**
  String get syncWillSendWhenOnline;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync Now'**
  String get syncNow;

  /// No description provided for @syncCompleted.
  ///
  /// In en, this message translates to:
  /// **'Sync check completed.'**
  String get syncCompleted;

  /// No description provided for @syncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync could not be completed. Please try again.'**
  String get syncFailed;

  /// No description provided for @syncAcknowledgedLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Acknowledged requests could not be loaded. Pull down to retry.'**
  String get syncAcknowledgedLoadFailed;

  /// No description provided for @syncNoAcknowledged.
  ///
  /// In en, this message translates to:
  /// **'No acknowledged requests yet.'**
  String get syncNoAcknowledged;

  /// No description provided for @syncWaitingToSend.
  ///
  /// In en, this message translates to:
  /// **'Waiting to Send'**
  String get syncWaitingToSend;

  /// No description provided for @syncSubmittedOn.
  ///
  /// In en, this message translates to:
  /// **'Submitted {date}'**
  String syncSubmittedOn(String date);

  /// No description provided for @queueEmergencyRequest.
  ///
  /// In en, this message translates to:
  /// **'Emergency request'**
  String get queueEmergencyRequest;

  /// No description provided for @queueQuickUpdate.
  ///
  /// In en, this message translates to:
  /// **'Quick update'**
  String get queueQuickUpdate;

  /// No description provided for @queueRoadReport.
  ///
  /// In en, this message translates to:
  /// **'Road report'**
  String get queueRoadReport;

  /// No description provided for @queueOfflineSubmission.
  ///
  /// In en, this message translates to:
  /// **'Offline submission'**
  String get queueOfflineSubmission;

  /// No description provided for @queueSavedOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device'**
  String get queueSavedOnDevice;

  /// No description provided for @queueRetryNeeded.
  ///
  /// In en, this message translates to:
  /// **'Retry needed'**
  String get queueRetryNeeded;

  /// No description provided for @queueNothingWaiting.
  ///
  /// In en, this message translates to:
  /// **'Nothing is waiting to send.'**
  String get queueNothingWaiting;

  /// No description provided for @queueSavedOn.
  ///
  /// In en, this message translates to:
  /// **'Saved {date}'**
  String queueSavedOn(String date);

  /// No description provided for @smsUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Emergency SMS update'**
  String get smsUpdateTitle;

  /// No description provided for @smsUpdateIntro.
  ///
  /// In en, this message translates to:
  /// **'Send an update to the flood coordinators by SMS. This works without mobile data, but needs cellular signal.'**
  String get smsUpdateIntro;

  /// No description provided for @smsUpdateNoNumberTitle.
  ///
  /// In en, this message translates to:
  /// **'Coordinator number not set'**
  String get smsUpdateNoNumberTitle;

  /// No description provided for @smsUpdateNoNumberBody.
  ///
  /// In en, this message translates to:
  /// **'No coordinator SMS number is configured in this app, so the SMS app cannot be opened. Call 999 if you are in danger.'**
  String get smsUpdateNoNumberBody;

  /// No description provided for @smsUpdateTo.
  ///
  /// In en, this message translates to:
  /// **'To: Flood coordinators'**
  String get smsUpdateTo;

  /// No description provided for @smsUpdateFindingCase.
  ///
  /// In en, this message translates to:
  /// **'Finding your active case...'**
  String get smsUpdateFindingCase;

  /// No description provided for @smsUpdateNoCase.
  ///
  /// In en, this message translates to:
  /// **'No active case found. Type the case ID from your SOS confirmation screen.'**
  String get smsUpdateNoCase;

  /// No description provided for @smsUpdateGettingGps.
  ///
  /// In en, this message translates to:
  /// **'Getting your GPS location...'**
  String get smsUpdateGettingGps;

  /// No description provided for @smsUpdateRefreshGps.
  ///
  /// In en, this message translates to:
  /// **'Refresh GPS'**
  String get smsUpdateRefreshGps;

  /// No description provided for @smsUpdateGpsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'GPS unavailable'**
  String get smsUpdateGpsUnavailable;

  /// No description provided for @smsUpdateGpsUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'{reason} The SMS will say \"GPS: Unavailable\". Add your location in the note below.'**
  String smsUpdateGpsUnavailableBody(String reason);

  /// No description provided for @smsUpdateLastKnown.
  ///
  /// In en, this message translates to:
  /// **'Last known location. {reason}'**
  String smsUpdateLastKnown(String reason);

  /// No description provided for @smsUpdateCurrentLocation.
  ///
  /// In en, this message translates to:
  /// **'Current location, about {meters} m'**
  String smsUpdateCurrentLocation(String meters);

  /// No description provided for @smsUpdateLocationOff.
  ///
  /// In en, this message translates to:
  /// **'Location is turned off.'**
  String get smsUpdateLocationOff;

  /// No description provided for @smsUpdateLocationNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Location permission is not allowed.'**
  String get smsUpdateLocationNotAllowed;

  /// No description provided for @smsUpdateGpsNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Current GPS is not available.'**
  String get smsUpdateGpsNotAvailable;

  /// No description provided for @smsUpdateEnterCaseId.
  ///
  /// In en, this message translates to:
  /// **'Enter the case ID to see the SMS preview.'**
  String get smsUpdateEnterCaseId;

  /// No description provided for @smsUpdateNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Your update (optional)'**
  String get smsUpdateNoteLabel;

  /// No description provided for @smsUpdateNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Example: Water at chest level, 2 children with us.'**
  String get smsUpdateNoteHint;

  /// No description provided for @smsUpdatePreview.
  ///
  /// In en, this message translates to:
  /// **'SMS preview'**
  String get smsUpdatePreview;

  /// No description provided for @smsUpdateOpenApp.
  ///
  /// In en, this message translates to:
  /// **'Open SMS app'**
  String get smsUpdateOpenApp;

  /// No description provided for @smsUpdateDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'You must press Send in your SMS app. SMS charges may apply. This app cannot confirm that the SMS was sent or delivered.'**
  String get smsUpdateDisclaimer;

  /// No description provided for @smsUpdateOpened.
  ///
  /// In en, this message translates to:
  /// **'SMS app opened. Press Send in your SMS app. This app cannot confirm that the SMS was sent.'**
  String get smsUpdateOpened;

  /// No description provided for @smsUpdateNotSent.
  ///
  /// In en, this message translates to:
  /// **'{message} No SMS was sent.'**
  String smsUpdateNotSent(String message);

  /// No description provided for @smsUpdateCouldNotOpen.
  ///
  /// In en, this message translates to:
  /// **'Could not open the SMS app. No SMS was sent.'**
  String get smsUpdateCouldNotOpen;

  /// No description provided for @sosFormTitle.
  ///
  /// In en, this message translates to:
  /// **'Request Emergency Help'**
  String get sosFormTitle;

  /// No description provided for @sosFormTellUs.
  ///
  /// In en, this message translates to:
  /// **'Tell us what is happening'**
  String get sosFormTellUs;

  /// No description provided for @sosFormDescribeIntro.
  ///
  /// In en, this message translates to:
  /// **'Describe your situation in Bahasa Melayu or English. AI can auto-fill the help type and number of people for you.'**
  String get sosFormDescribeIntro;

  /// No description provided for @sosFormDescribeLabel.
  ///
  /// In en, this message translates to:
  /// **'Describe your situation'**
  String get sosFormDescribeLabel;

  /// No description provided for @sosFormDescribeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Air naik paras pinggang, ada 4 orang termasuk warga emas perlukan bantuan pindah'**
  String get sosFormDescribeHint;

  /// No description provided for @sosFormDescribeFirst.
  ///
  /// In en, this message translates to:
  /// **'Please describe what is happening first.'**
  String get sosFormDescribeFirst;

  /// No description provided for @sosFormAnalyzing.
  ///
  /// In en, this message translates to:
  /// **'Analyzing with AI...'**
  String get sosFormAnalyzing;

  /// No description provided for @sosFormAutoFill.
  ///
  /// In en, this message translates to:
  /// **'Auto-Fill Details with AI'**
  String get sosFormAutoFill;

  /// No description provided for @sosFormLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'Your location'**
  String get sosFormLocationLabel;

  /// No description provided for @sosFormLocationHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your address or current location'**
  String get sosFormLocationHint;

  /// No description provided for @sosFormLocationRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your location.'**
  String get sosFormLocationRequired;

  /// No description provided for @sosFormTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Help / Emergency type'**
  String get sosFormTypeLabel;

  /// No description provided for @sosFormPeopleLabel.
  ///
  /// In en, this message translates to:
  /// **'Number of people affected'**
  String get sosFormPeopleLabel;

  /// No description provided for @sosFormPeopleHint.
  ///
  /// In en, this message translates to:
  /// **'Enter number of people'**
  String get sosFormPeopleHint;

  /// No description provided for @sosFormPeopleMin.
  ///
  /// In en, this message translates to:
  /// **'Enter a number of at least 1.'**
  String get sosFormPeopleMin;

  /// No description provided for @sosFormWhoNeedsHelp.
  ///
  /// In en, this message translates to:
  /// **'Who needs help?'**
  String get sosFormWhoNeedsHelp;

  /// No description provided for @sosFormWhoNeedsHelpIntro.
  ///
  /// In en, this message translates to:
  /// **'Select everyone who needs help. Some chips may be selected from your household profile. You can change them.'**
  String get sosFormWhoNeedsHelpIntro;

  /// No description provided for @sosFormMedicalNeeded.
  ///
  /// In en, this message translates to:
  /// **'Medical assistance is needed'**
  String get sosFormMedicalNeeded;

  /// No description provided for @sosFormAiApplied.
  ///
  /// In en, this message translates to:
  /// **'AI details confirmed and applied to your SOS request.'**
  String get sosFormAiApplied;

  /// No description provided for @sosFormConfirmAi.
  ///
  /// In en, this message translates to:
  /// **'Please confirm the AI summary details or switch to manual form before submitting.'**
  String get sosFormConfirmAi;

  /// No description provided for @sosFormOriginalNote.
  ///
  /// In en, this message translates to:
  /// **'Original note: {note}'**
  String sosFormOriginalNote(String note);

  /// No description provided for @helpTypeEvacuation.
  ///
  /// In en, this message translates to:
  /// **'Evacuation'**
  String get helpTypeEvacuation;

  /// No description provided for @helpTypeWalkingSupport.
  ///
  /// In en, this message translates to:
  /// **'Walking Support'**
  String get helpTypeWalkingSupport;

  /// No description provided for @helpTypeWaterInside.
  ///
  /// In en, this message translates to:
  /// **'Water Inside House'**
  String get helpTypeWaterInside;

  /// No description provided for @helpTypeFlooding.
  ///
  /// In en, this message translates to:
  /// **'Flooding'**
  String get helpTypeFlooding;

  /// No description provided for @helpTypeTrapped.
  ///
  /// In en, this message translates to:
  /// **'Trapped'**
  String get helpTypeTrapped;

  /// No description provided for @helpTypeMedical.
  ///
  /// In en, this message translates to:
  /// **'Medical emergency'**
  String get helpTypeMedical;

  /// No description provided for @helpTypeOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get helpTypeOther;

  /// No description provided for @aiSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Summary & Auto-Filled Details'**
  String get aiSummaryTitle;

  /// No description provided for @aiSummaryConfirmedTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Details Confirmed'**
  String get aiSummaryConfirmedTitle;

  /// No description provided for @aiSummaryHelpType.
  ///
  /// In en, this message translates to:
  /// **'Help Type'**
  String get aiSummaryHelpType;

  /// No description provided for @aiSummaryNumberOfPeople.
  ///
  /// In en, this message translates to:
  /// **'Number of People'**
  String get aiSummaryNumberOfPeople;

  /// No description provided for @aiSummarySituation.
  ///
  /// In en, this message translates to:
  /// **'Situation Summary'**
  String get aiSummarySituation;

  /// No description provided for @aiSummaryPeopleAffected.
  ///
  /// In en, this message translates to:
  /// **'People Affected'**
  String get aiSummaryPeopleAffected;

  /// No description provided for @aiSummaryPeopleValue.
  ///
  /// In en, this message translates to:
  /// **'{count} person(s)'**
  String aiSummaryPeopleValue(int count);

  /// No description provided for @aiSummaryPeopleMin.
  ///
  /// In en, this message translates to:
  /// **'Please enter at least 1 person affected.'**
  String get aiSummaryPeopleMin;

  /// No description provided for @aiSummaryUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update Confirmed Details'**
  String get aiSummaryUpdate;

  /// No description provided for @aiSummaryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm & Auto-Fill'**
  String get aiSummaryConfirm;

  /// No description provided for @aiSummarySwitchManual.
  ///
  /// In en, this message translates to:
  /// **'Switch to manual form instead'**
  String get aiSummarySwitchManual;

  /// No description provided for @depthTitle.
  ///
  /// In en, this message translates to:
  /// **'Flood Photo & Water Depth'**
  String get depthTitle;

  /// No description provided for @depthIntro.
  ///
  /// In en, this message translates to:
  /// **'Take a photo of the flood water so responders can assess severity.'**
  String get depthIntro;

  /// No description provided for @depthProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing photo...'**
  String get depthProcessing;

  /// No description provided for @depthTakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take Flood Photo'**
  String get depthTakePhoto;

  /// No description provided for @depthRetake.
  ///
  /// In en, this message translates to:
  /// **'Retake Photo'**
  String get depthRetake;

  /// No description provided for @depthEmptyFile.
  ///
  /// In en, this message translates to:
  /// **'Selected image file is empty.'**
  String get depthEmptyFile;

  /// No description provided for @depthTooLargeBefore.
  ///
  /// In en, this message translates to:
  /// **'Please choose an image smaller than 20 MB.'**
  String get depthTooLargeBefore;

  /// No description provided for @depthTooLargeAfter.
  ///
  /// In en, this message translates to:
  /// **'Photo must be under 5 MB after compression.'**
  String get depthTooLargeAfter;

  /// No description provided for @depthNoPhoto.
  ///
  /// In en, this message translates to:
  /// **'No photo was selected.'**
  String get depthNoPhoto;

  /// No description provided for @depthLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load photo ({error}). Please try another image.'**
  String depthLoadFailed(String error);

  /// No description provided for @depthRecoverFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load recovered photo: {error}'**
  String depthRecoverFailed(String error);

  /// No description provided for @depthPreviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Preview unavailable: {error}'**
  String depthPreviewUnavailable(String error);

  /// No description provided for @depthAiUnavailable.
  ///
  /// In en, this message translates to:
  /// **'AI depth estimate is not available right now (offline or unclear photo). Please select the water depth manually below.'**
  String get depthAiUnavailable;

  /// No description provided for @depthAiEstimated.
  ///
  /// In en, this message translates to:
  /// **'AI estimated: {range} ({level}). This is only an estimate. Tap another option below to correct it.'**
  String depthAiEstimated(String level, String range);

  /// No description provided for @depthSelectDepth.
  ///
  /// In en, this message translates to:
  /// **'Select water depth'**
  String get depthSelectDepth;

  /// No description provided for @depthSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected: {label} ({range}) — {description}'**
  String depthSelected(String description, String label, String range);

  /// No description provided for @gpsServicesOff.
  ///
  /// In en, this message translates to:
  /// **'Location services are off.'**
  String get gpsServicesOff;

  /// No description provided for @gpsPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Location permission was denied.'**
  String get gpsPermissionDenied;

  /// No description provided for @gpsPermissionBlocked.
  ///
  /// In en, this message translates to:
  /// **'Location permission is blocked. Enable it in app settings.'**
  String get gpsPermissionBlocked;

  /// No description provided for @gpsNoFreshLocation.
  ///
  /// In en, this message translates to:
  /// **'Could not get a fresh location.'**
  String get gpsNoFreshLocation;

  /// No description provided for @gpsRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry location'**
  String get gpsRetry;

  /// No description provided for @gpsLatitude.
  ///
  /// In en, this message translates to:
  /// **'Latitude: {value}'**
  String gpsLatitude(String value);

  /// No description provided for @gpsLongitude.
  ///
  /// In en, this message translates to:
  /// **'Longitude: {value}'**
  String gpsLongitude(String value);

  /// No description provided for @gpsAccuracy.
  ///
  /// In en, this message translates to:
  /// **'Accuracy: ±{meters} m'**
  String gpsAccuracy(String meters);

  /// No description provided for @gpsUsingLastKnown.
  ///
  /// In en, this message translates to:
  /// **'Using last known location'**
  String get gpsUsingLastKnown;

  /// No description provided for @gpsUsingLastKnownReason.
  ///
  /// In en, this message translates to:
  /// **'Using last known location — {reason}'**
  String gpsUsingLastKnownReason(String reason);

  /// No description provided for @gpsCaptured.
  ///
  /// In en, this message translates to:
  /// **'Captured: {time}'**
  String gpsCaptured(String time);

  /// No description provided for @gpsGetting.
  ///
  /// In en, this message translates to:
  /// **'Getting your current location…'**
  String get gpsGetting;

  /// No description provided for @gpsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Location is unavailable.'**
  String get gpsUnavailable;

  /// No description provided for @gpsOpeningSettings.
  ///
  /// In en, this message translates to:
  /// **'Opening settings…'**
  String get gpsOpeningSettings;

  /// No description provided for @sendGpsAttached.
  ///
  /// In en, this message translates to:
  /// **'GPS attached'**
  String get sendGpsAttached;

  /// No description provided for @sendAddGps.
  ///
  /// In en, this message translates to:
  /// **'Add GPS'**
  String get sendAddGps;

  /// No description provided for @sendOptionalPhoto.
  ///
  /// In en, this message translates to:
  /// **'Optional photo'**
  String get sendOptionalPhoto;

  /// No description provided for @sendPhotoAttached.
  ///
  /// In en, this message translates to:
  /// **'Photo attached'**
  String get sendPhotoAttached;

  /// No description provided for @sendRemovePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get sendRemovePhoto;

  /// No description provided for @sendGpsReady.
  ///
  /// In en, this message translates to:
  /// **'GPS coordinates ready for submission.'**
  String get sendGpsReady;

  /// No description provided for @sendGpsCapturedConfirm.
  ///
  /// In en, this message translates to:
  /// **'GPS captured. Confirm your written location too.'**
  String get sendGpsCapturedConfirm;

  /// No description provided for @sendGpsUnavailableNote.
  ///
  /// In en, this message translates to:
  /// **'GPS unavailable. You can still submit using your written location; the SMS will state GPS is unavailable.'**
  String get sendGpsUnavailableNote;

  /// No description provided for @sendLocationServicesDisabled.
  ///
  /// In en, this message translates to:
  /// **'Location services are disabled.'**
  String get sendLocationServicesDisabled;

  /// No description provided for @sendLocationPermissionNotGranted.
  ///
  /// In en, this message translates to:
  /// **'Location permission was not granted.'**
  String get sendLocationPermissionNotGranted;

  /// No description provided for @sendPhotoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Choose an image below 20 MB.'**
  String get sendPhotoTooLarge;

  /// No description provided for @sendPhotoCompressedTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The compressed photo must be below 5 MB.'**
  String get sendPhotoCompressedTooLarge;

  /// No description provided for @sendPhotoAttachFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not attach this photo. Choose another image or continue without a photo.'**
  String get sendPhotoAttachFailed;

  /// No description provided for @sendSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving / sending...'**
  String get sendSaving;

  /// No description provided for @sendSaveForSync.
  ///
  /// In en, this message translates to:
  /// **'Save Rescue Request for Sync'**
  String get sendSaveForSync;

  /// No description provided for @sendRescueRequest.
  ///
  /// In en, this message translates to:
  /// **'Send Rescue Request'**
  String get sendRescueRequest;

  /// No description provided for @sendSmsInstead.
  ///
  /// In en, this message translates to:
  /// **'Send by SMS Instead'**
  String get sendSmsInstead;

  /// No description provided for @sendSmsAgain.
  ///
  /// In en, this message translates to:
  /// **'Open SMS Again'**
  String get sendSmsAgain;

  /// No description provided for @sendNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'No network connection detected. SMS still requires cellular service and a configured agency recipient.'**
  String get sendNoNetwork;

  /// No description provided for @sendCaseId.
  ///
  /// In en, this message translates to:
  /// **'Case ID: {id}'**
  String sendCaseId(String id);

  /// No description provided for @sendCaseLocked.
  ///
  /// In en, this message translates to:
  /// **'This case is locked to the reviewed contents for safe retry. Later form edits will not change this case.'**
  String get sendCaseLocked;

  /// No description provided for @sendSaveNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm that this request was saved locally. Keep this screen open and retry. Do not assume rescue services received it.'**
  String get sendSaveNotConfirmed;

  /// No description provided for @sendNetworkNowAvailable.
  ///
  /// In en, this message translates to:
  /// **'A network connection is now available. Use Send Rescue Request instead. No SMS application was opened.'**
  String get sendNetworkNowAvailable;

  /// No description provided for @sendConnectivityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Could not check connectivity. Retry after the connection status is known. No SMS application was opened.'**
  String get sendConnectivityUnknown;

  /// No description provided for @sendLocalSaved.
  ///
  /// In en, this message translates to:
  /// **'Case {id} was saved locally for internet sync.'**
  String sendLocalSaved(String id);

  /// No description provided for @sendLocalNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm a local save for case {id}. No automatic internet retry is confirmed. Keep this screen open and retain the case ID.'**
  String sendLocalNotConfirmed(String id);

  /// No description provided for @sendNoSmsSent.
  ///
  /// In en, this message translates to:
  /// **'{status} No SMS has been sent by this app.'**
  String sendNoSmsSent(String status);

  /// No description provided for @sendNoSmsNumber.
  ///
  /// In en, this message translates to:
  /// **'{status} No approved rescue SMS number is configured, so no SMS application was opened.'**
  String sendNoSmsNumber(String status);

  /// No description provided for @sendOpenSmsTitle.
  ///
  /// In en, this message translates to:
  /// **'Open SMS application?'**
  String get sendOpenSmsTitle;

  /// No description provided for @sendOpenSmsBody.
  ///
  /// In en, this message translates to:
  /// **'{status}\n\nYou must press Send in your SMS app. SMS charges may apply. Cellular service is required. This app cannot confirm SMS sending or delivery. The SMS will use the same case ID.'**
  String sendOpenSmsBody(String status);

  /// No description provided for @sendOpenSmsButton.
  ///
  /// In en, this message translates to:
  /// **'Open SMS'**
  String get sendOpenSmsButton;

  /// No description provided for @sendSmsOpened.
  ///
  /// In en, this message translates to:
  /// **'SMS application opened for case {id}. Sending and delivery are not confirmed. {status}'**
  String sendSmsOpened(String id, String status);

  /// No description provided for @sendSmsHandoffFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the SMS handoff. Keep this screen open and verify the local save status. Do not assume an SMS was sent.'**
  String get sendSmsHandoffFailed;

  /// No description provided for @voiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Emergency Description'**
  String get voiceTitle;

  /// No description provided for @voiceHint.
  ///
  /// In en, this message translates to:
  /// **'Describe your situation or tap the mic to speak (BM / EN)...'**
  String get voiceHint;

  /// No description provided for @voiceLanguage.
  ///
  /// In en, this message translates to:
  /// **'Voice Language:'**
  String get voiceLanguage;

  /// No description provided for @voiceLanguageBm.
  ///
  /// In en, this message translates to:
  /// **'BM (Bahasa Melayu)'**
  String get voiceLanguageBm;

  /// No description provided for @voiceLanguageEn.
  ///
  /// In en, this message translates to:
  /// **'EN (English)'**
  String get voiceLanguageEn;

  /// No description provided for @voiceStop.
  ///
  /// In en, this message translates to:
  /// **'Stop recording'**
  String get voiceStop;

  /// No description provided for @voiceRecord.
  ///
  /// In en, this message translates to:
  /// **'Record voice ({language})'**
  String voiceRecord(String language);

  /// No description provided for @voiceListeningNow.
  ///
  /// In en, this message translates to:
  /// **'Listening... speak now'**
  String get voiceListeningNow;

  /// No description provided for @voiceListeningLang.
  ///
  /// In en, this message translates to:
  /// **'Listening ({language})... Speak now.'**
  String voiceListeningLang(String language);

  /// No description provided for @voiceLive.
  ///
  /// In en, this message translates to:
  /// **'Live: \"{text}\"'**
  String voiceLive(String text);

  /// No description provided for @voiceNoSpeechTapMic.
  ///
  /// In en, this message translates to:
  /// **'No speech detected. Please tap the mic and speak clearly.'**
  String get voiceNoSpeechTapMic;

  /// No description provided for @voiceNoSpeechTryAgain.
  ///
  /// In en, this message translates to:
  /// **'No speech detected. Tap the mic to try again.'**
  String get voiceNoSpeechTryAgain;

  /// No description provided for @voiceNoSpeechCloser.
  ///
  /// In en, this message translates to:
  /// **'No speech detected. Please speak closer to the microphone.'**
  String get voiceNoSpeechCloser;

  /// No description provided for @voiceMicDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission denied or speech service unavailable. Please enable mic access in Settings or type manually.'**
  String get voiceMicDenied;

  /// No description provided for @voiceMicDeniedAndroid.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission denied. Please allow mic access in Android Settings or type manually.'**
  String get voiceMicDeniedAndroid;

  /// No description provided for @voiceError.
  ///
  /// In en, this message translates to:
  /// **'Speech error ({error}). You can type your message directly.'**
  String voiceError(String error);

  /// No description provided for @sosConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Rescue request'**
  String get sosConfirmTitle;

  /// No description provided for @sosConfirmSavedPending.
  ///
  /// In en, this message translates to:
  /// **'Saved — confirmation pending'**
  String get sosConfirmSavedPending;

  /// No description provided for @sosConfirmReceived.
  ///
  /// In en, this message translates to:
  /// **'Request received by server'**
  String get sosConfirmReceived;

  /// No description provided for @sosConfirmSavedBody.
  ///
  /// In en, this message translates to:
  /// **'Your request is saved on this device. Server receipt has not been confirmed. It will be retried while you are signed in and the app is running.'**
  String get sosConfirmSavedBody;

  /// No description provided for @sosConfirmReceivedBody.
  ///
  /// In en, this message translates to:
  /// **'The ResQFlood server confirmed your request. This does not mean a responder has been assigned.'**
  String get sosConfirmReceivedBody;

  /// No description provided for @sosConfirmCaseIdHelp.
  ///
  /// In en, this message translates to:
  /// **'Use this same case ID when contacting responders.'**
  String get sosConfirmCaseIdHelp;

  /// No description provided for @sosConfirmReturnHome.
  ///
  /// In en, this message translates to:
  /// **'Return to Home'**
  String get sosConfirmReturnHome;

  /// No description provided for @sosConfirmViewActive.
  ///
  /// In en, this message translates to:
  /// **'View active request'**
  String get sosConfirmViewActive;

  /// No description provided for @trackTitle.
  ///
  /// In en, this message translates to:
  /// **'Active Request'**
  String get trackTitle;

  /// No description provided for @trackBeingTracked.
  ///
  /// In en, this message translates to:
  /// **'Your request is being tracked'**
  String get trackBeingTracked;

  /// No description provided for @trackNoActive.
  ///
  /// In en, this message translates to:
  /// **'You do not have an active emergency request.'**
  String get trackNoActive;

  /// No description provided for @trackCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to check your request. Retrying automatically...'**
  String get trackCheckFailed;

  /// No description provided for @trackIdUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The request ID is unavailable.'**
  String get trackIdUnavailable;

  /// No description provided for @trackCancelled.
  ///
  /// In en, this message translates to:
  /// **'Your request has been cancelled. The response team has been released.'**
  String get trackCancelled;

  /// No description provided for @trackUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to update your request: {error}'**
  String trackUpdateFailed(String error);

  /// No description provided for @trackCurrentStatus.
  ///
  /// In en, this message translates to:
  /// **'CURRENT STATUS'**
  String get trackCurrentStatus;

  /// No description provided for @trackLastKnownEtaHeading.
  ///
  /// In en, this message translates to:
  /// **'LAST-KNOWN ETA'**
  String get trackLastKnownEtaHeading;

  /// No description provided for @trackLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated: {time}'**
  String trackLastUpdated(String time);

  /// No description provided for @trackSavedInfoNotice.
  ///
  /// In en, this message translates to:
  /// **'This is the last saved information. Live updates are temporarily unavailable.'**
  String get trackSavedInfoNotice;

  /// No description provided for @trackLiveEtaMap.
  ///
  /// In en, this message translates to:
  /// **'LIVE ETA MAP'**
  String get trackLiveEtaMap;

  /// No description provided for @trackRescueProgress.
  ///
  /// In en, this message translates to:
  /// **'RESCUE PROGRESS'**
  String get trackRescueProgress;

  /// No description provided for @trackUpdating.
  ///
  /// In en, this message translates to:
  /// **'Updating request...'**
  String get trackUpdating;

  /// No description provided for @trackIAmSafe.
  ///
  /// In en, this message translates to:
  /// **'I Am Safe'**
  String get trackIAmSafe;

  /// No description provided for @trackAcknowledgedActive.
  ///
  /// In en, this message translates to:
  /// **'Last-known ETA: {value}'**
  String trackAcknowledgedActive(String value);

  /// No description provided for @stepperTitle.
  ///
  /// In en, this message translates to:
  /// **'Request Progress'**
  String get stepperTitle;

  /// No description provided for @stepAcknowledged.
  ///
  /// In en, this message translates to:
  /// **'Request Acknowledged'**
  String get stepAcknowledged;

  /// No description provided for @stepAcknowledgedDesc.
  ///
  /// In en, this message translates to:
  /// **'Your emergency request has been acknowledged.'**
  String get stepAcknowledgedDesc;

  /// No description provided for @stepAssigned.
  ///
  /// In en, this message translates to:
  /// **'Team Assigned'**
  String get stepAssigned;

  /// No description provided for @stepAssignedDesc.
  ///
  /// In en, this message translates to:
  /// **'A response team has been assigned.'**
  String get stepAssignedDesc;

  /// No description provided for @stepOnTheWay.
  ///
  /// In en, this message translates to:
  /// **'On the Way'**
  String get stepOnTheWay;

  /// No description provided for @stepOnTheWayDesc.
  ///
  /// In en, this message translates to:
  /// **'The response team is travelling to your location.'**
  String get stepOnTheWayDesc;

  /// No description provided for @stepCompleted.
  ///
  /// In en, this message translates to:
  /// **'Rescue Completed'**
  String get stepCompleted;

  /// No description provided for @stepCompletedDesc.
  ///
  /// In en, this message translates to:
  /// **'The rescue operation has been completed.'**
  String get stepCompletedDesc;

  /// No description provided for @stepWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for update'**
  String get stepWaiting;

  /// No description provided for @stepTimeNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Time not recorded'**
  String get stepTimeNotRecorded;

  /// No description provided for @mapLocationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Location unavailable'**
  String get mapLocationUnavailable;

  /// No description provided for @mapAppearsWhenGps.
  ///
  /// In en, this message translates to:
  /// **'A map will appear when GPS coordinates are available from your device or the rescue team.'**
  String get mapAppearsWhenGps;

  /// No description provided for @mapNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Map not available'**
  String get mapNotAvailable;

  /// No description provided for @mapAppearsWhenAvailable.
  ///
  /// In en, this message translates to:
  /// **'The map appears when your GPS location or the rescue team location is available.'**
  String get mapAppearsWhenAvailable;

  /// No description provided for @mapCheckingTeam.
  ///
  /// In en, this message translates to:
  /// **'Checking for the rescue team location...'**
  String get mapCheckingTeam;

  /// No description provided for @mapTeamUnavailableTemp.
  ///
  /// In en, this message translates to:
  /// **'Live team location is temporarily unavailable.'**
  String get mapTeamUnavailableTemp;

  /// No description provided for @mapTeamNotShared.
  ///
  /// In en, this message translates to:
  /// **'Your location is shown. The rescue team has not shared a live location yet.'**
  String get mapTeamNotShared;

  /// No description provided for @mapTeamUpdated.
  ///
  /// In en, this message translates to:
  /// **'Team location updated: {time}'**
  String mapTeamUpdated(String time);

  /// No description provided for @mapTeamFetchFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not retrieve the latest team location.'**
  String get mapTeamFetchFailed;

  /// No description provided for @etaNotAvailableYet.
  ///
  /// In en, this message translates to:
  /// **'ETA not available yet'**
  String get etaNotAvailableYet;

  /// No description provided for @etaLessThanMinute.
  ///
  /// In en, this message translates to:
  /// **'less than 1 min'**
  String get etaLessThanMinute;

  /// No description provided for @etaMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String etaMinutes(int minutes);

  /// No description provided for @etaLastKnown.
  ///
  /// In en, this message translates to:
  /// **'Last-known ETA: {value}'**
  String etaLastKnown(String value);

  /// No description provided for @etaAbout.
  ///
  /// In en, this message translates to:
  /// **'ETA: about {value}'**
  String etaAbout(String value);

  /// No description provided for @etaPlain.
  ///
  /// In en, this message translates to:
  /// **'ETA: {value}'**
  String etaPlain(String value);

  /// No description provided for @etaOfflineSaved.
  ///
  /// In en, this message translates to:
  /// **'Offline. Showing the last saved information.'**
  String get etaOfflineSaved;

  /// No description provided for @etaOfflineUpdated.
  ///
  /// In en, this message translates to:
  /// **'Offline. Last updated {time}.'**
  String etaOfflineUpdated(String time);

  /// No description provided for @etaEstimatedFromDistance.
  ///
  /// In en, this message translates to:
  /// **'Estimated from distance. The team will confirm.'**
  String get etaEstimatedFromDistance;

  /// No description provided for @etaNoTeamAssigned.
  ///
  /// In en, this message translates to:
  /// **'A rescue team has not been assigned yet. The team appears on the map once assigned.'**
  String get etaNoTeamAssigned;

  /// No description provided for @etaTeamLocationNotYet.
  ///
  /// In en, this message translates to:
  /// **'Rescue team location is not available yet.'**
  String get etaTeamLocationNotYet;

  /// No description provided for @etaTeamLocationNotYetYours.
  ///
  /// In en, this message translates to:
  /// **'Rescue team location is not available yet. Your location is shown.'**
  String get etaTeamLocationNotYetYours;

  /// No description provided for @etaTeamLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Team location last seen {time}.'**
  String etaTeamLastSeen(String time);

  /// No description provided for @etaTeamUpdated.
  ///
  /// In en, this message translates to:
  /// **'Team location updated {time}.'**
  String etaTeamUpdated(String time);

  /// No description provided for @etaNoGps.
  ///
  /// In en, this message translates to:
  /// **'Your GPS location is not available on this request.'**
  String get etaNoGps;

  /// No description provided for @safeNotYet.
  ///
  /// In en, this message translates to:
  /// **'Not yet'**
  String get safeNotYet;

  /// No description provided for @safeTitle.
  ///
  /// In en, this message translates to:
  /// **'I am safe'**
  String get safeTitle;

  /// No description provided for @safeIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose what best describes your situation. This will update your active rescue request.'**
  String get safeIntro;

  /// No description provided for @safeAtHome.
  ///
  /// In en, this message translates to:
  /// **'Safe at Home'**
  String get safeAtHome;

  /// No description provided for @safeAtHomeDesc.
  ///
  /// In en, this message translates to:
  /// **'I am safe and no longer need a rescue team.'**
  String get safeAtHomeDesc;

  /// No description provided for @safeAtHomeConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Confirm I am safe at home'**
  String get safeAtHomeConfirmButton;

  /// No description provided for @safeAtHomeDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm you are safe at home?'**
  String get safeAtHomeDialogTitle;

  /// No description provided for @safeAtHomeDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Your rescue request will be cancelled and the assigned responder will be released.'**
  String get safeAtHomeDialogBody;

  /// No description provided for @safeYes.
  ///
  /// In en, this message translates to:
  /// **'Yes, I am safe'**
  String get safeYes;

  /// No description provided for @safeArrivedPps.
  ///
  /// In en, this message translates to:
  /// **'Arrived at PPS'**
  String get safeArrivedPps;

  /// No description provided for @safeArrivedPpsDesc.
  ///
  /// In en, this message translates to:
  /// **'I have reached a temporary relief centre (PPS).'**
  String get safeArrivedPpsDesc;

  /// No description provided for @safeArrivedPpsConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Confirm arrival at PPS'**
  String get safeArrivedPpsConfirmButton;

  /// No description provided for @safeArrivedPpsDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm arrival at PPS?'**
  String get safeArrivedPpsDialogTitle;

  /// No description provided for @safeArrivedPpsDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Your rescue request will be closed. You can then show your QR pass for shelter check-in.'**
  String get safeArrivedPpsDialogBody;

  /// No description provided for @safeConfirmArrival.
  ///
  /// In en, this message translates to:
  /// **'Confirm arrival'**
  String get safeConfirmArrival;

  /// No description provided for @qrTitle.
  ///
  /// In en, this message translates to:
  /// **'PPS Shelter QR Pass'**
  String get qrTitle;

  /// No description provided for @qrArrivalConfirmed.
  ///
  /// In en, this message translates to:
  /// **'You have confirmed your arrival'**
  String get qrArrivalConfirmed;

  /// No description provided for @qrShowToTeam.
  ///
  /// In en, this message translates to:
  /// **'Show this QR pass to the PPS registration team.'**
  String get qrShowToTeam;

  /// No description provided for @qrKeepAvailable.
  ///
  /// In en, this message translates to:
  /// **'Keep this pass available for shelter check-in.'**
  String get qrKeepAvailable;

  /// No description provided for @qrPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing your personal shelter pass...'**
  String get qrPreparing;

  /// No description provided for @qrUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Your personal shelter pass is unavailable.'**
  String get qrUnavailable;

  /// No description provided for @qrCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Please check your connection and try again.'**
  String get qrCheckConnection;

  /// No description provided for @qrPersonalPass.
  ///
  /// In en, this message translates to:
  /// **'Personal Shelter Pass'**
  String get qrPersonalPass;

  /// No description provided for @qrOfflineCached.
  ///
  /// In en, this message translates to:
  /// **'Offline cached pass — online verification is required before shelter check-in.'**
  String get qrOfflineCached;

  /// No description provided for @qrShowToRegistration.
  ///
  /// In en, this message translates to:
  /// **'Show this QR code to the shelter registration team.'**
  String get qrShowToRegistration;

  /// No description provided for @qrHouseholdSize.
  ///
  /// In en, this message translates to:
  /// **'Household size: {count}'**
  String qrHouseholdSize(int count);

  /// No description provided for @qrRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh pass'**
  String get qrRefresh;

  /// No description provided for @qrDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'This pass identifies your resident account. It does not mean you have been checked in.'**
  String get qrDisclaimer;

  /// No description provided for @qrSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to access your shelter pass.'**
  String get qrSignInRequired;

  /// No description provided for @qrInvalid.
  ///
  /// In en, this message translates to:
  /// **'The server returned an invalid shelter pass.'**
  String get qrInvalid;

  /// No description provided for @quickTitle.
  ///
  /// In en, this message translates to:
  /// **'QUICK UPDATES'**
  String get quickTitle;

  /// No description provided for @quickIntro.
  ///
  /// In en, this message translates to:
  /// **'Tap once to tell your rescue team what has changed.'**
  String get quickIntro;

  /// No description provided for @quickWaterRising.
  ///
  /// In en, this message translates to:
  /// **'Water Rising'**
  String get quickWaterRising;

  /// No description provided for @quickWaterRisingDesc.
  ///
  /// In en, this message translates to:
  /// **'The water level is rising at our location.'**
  String get quickWaterRisingDesc;

  /// No description provided for @quickInjured.
  ///
  /// In en, this message translates to:
  /// **'Someone Injured'**
  String get quickInjured;

  /// No description provided for @quickInjuredDesc.
  ///
  /// In en, this message translates to:
  /// **'Someone here is injured and needs medical help.'**
  String get quickInjuredDesc;

  /// No description provided for @quickNeedMedicine.
  ///
  /// In en, this message translates to:
  /// **'Need Medicine'**
  String get quickNeedMedicine;

  /// No description provided for @quickNeedMedicineDesc.
  ///
  /// In en, this message translates to:
  /// **'We need medicine.'**
  String get quickNeedMedicineDesc;

  /// No description provided for @quickMoved.
  ///
  /// In en, this message translates to:
  /// **'We Have Moved'**
  String get quickMoved;

  /// No description provided for @quickMovedDesc.
  ///
  /// In en, this message translates to:
  /// **'We have moved away from the location in our request.'**
  String get quickMovedDesc;

  /// No description provided for @quickSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The update could not be saved on this device.'**
  String get quickSaveFailed;

  /// No description provided for @quickNotAccepted.
  ///
  /// In en, this message translates to:
  /// **'The rescue team could not accept this update. Your request may no longer be active.'**
  String get quickNotAccepted;

  /// No description provided for @quickSendFailedType.
  ///
  /// In en, this message translates to:
  /// **'Unable to send \"{label}\". Please try again.'**
  String quickSendFailedType(String label);

  /// No description provided for @quickSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to send update.'**
  String get quickSendFailed;

  /// No description provided for @quickSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'\"{label}\" saved at {time}. It will send automatically when you are back online.'**
  String quickSavedOffline(String label, String time);

  /// No description provided for @quickSent.
  ///
  /// In en, this message translates to:
  /// **'\"{label}\" sent to the rescue team at {time}.'**
  String quickSent(String label, String time);

  /// No description provided for @quickResultQueued.
  ///
  /// In en, this message translates to:
  /// **'{label}: queued at {time}'**
  String quickResultQueued(String label, String time);

  /// No description provided for @quickResultSent.
  ///
  /// In en, this message translates to:
  /// **'{label}: sent at {time}'**
  String quickResultSent(String label, String time);

  /// No description provided for @quickOfflineNotice.
  ///
  /// In en, this message translates to:
  /// **'You are offline. This update is saved on your phone and will send automatically when you are back online.'**
  String get quickOfflineNotice;

  /// No description provided for @quickSendBySms.
  ///
  /// In en, this message translates to:
  /// **'Send by SMS now'**
  String get quickSendBySms;

  /// No description provided for @quickSmsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This device could not open an SMS app. Your update stays queued and will send when you are online.'**
  String get quickSmsUnavailable;

  /// No description provided for @guidanceTitle.
  ///
  /// In en, this message translates to:
  /// **'AI SAFETY GUIDANCE'**
  String get guidanceTitle;

  /// No description provided for @guidanceSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Saved offline • {done}/{total} completed'**
  String guidanceSavedOffline(int done, int total);

  /// No description provided for @guidanceSituation.
  ///
  /// In en, this message translates to:
  /// **'Your situation (tap to tailor checklist):'**
  String get guidanceSituation;

  /// No description provided for @shareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share My Location'**
  String get shareTitle;

  /// No description provided for @shareGetting.
  ///
  /// In en, this message translates to:
  /// **'Getting your location...'**
  String get shareGetting;

  /// No description provided for @shareSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sends a map link of where you are now to family through WhatsApp, SMS or any app.'**
  String get shareSubtitle;

  /// No description provided for @shareOffNote.
  ///
  /// In en, this message translates to:
  /// **'Location Sharing is off in Settings. Your location will not be shared.'**
  String get shareOffNote;

  /// No description provided for @shareOffError.
  ///
  /// In en, this message translates to:
  /// **'Location Sharing is off. Turn it on in Settings to share your location link.'**
  String get shareOffError;

  /// No description provided for @shareNoLocation.
  ///
  /// In en, this message translates to:
  /// **'Your location is not available yet. Turn on GPS and location permission, then try again.'**
  String get shareNoLocation;

  /// No description provided for @shareSheetSubject.
  ///
  /// In en, this message translates to:
  /// **'My location from ResQFlood'**
  String get shareSheetSubject;

  /// No description provided for @shareShared.
  ///
  /// In en, this message translates to:
  /// **'Location link shared.'**
  String get shareShared;

  /// No description provided for @shareMenuFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to open the share menu. Please try again.'**
  String get shareMenuFailed;

  /// No description provided for @areaTitle.
  ///
  /// In en, this message translates to:
  /// **'Download my area'**
  String get areaTitle;

  /// No description provided for @areaWebOnly.
  ///
  /// In en, this message translates to:
  /// **'Offline download is only available in the phone app.'**
  String get areaWebOnly;

  /// No description provided for @areaIntro.
  ///
  /// In en, this message translates to:
  /// **'Save your area so ResQFlood still helps when there is no internet: the map, shelters, blocked roads, safety tips and the water depth model.'**
  String get areaIntro;

  /// No description provided for @areaLocationOffNotice.
  ///
  /// In en, this message translates to:
  /// **'Location is off, so the default area (Shah Alam) is selected. Turn on location and tap \"Use my location\".'**
  String get areaLocationOffNotice;

  /// No description provided for @areaDefaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Shah Alam (default)'**
  String get areaDefaultLabel;

  /// No description provided for @areaMyLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'My location ({lat}, {lng})'**
  String areaMyLocationLabel(String lat, String lng);

  /// No description provided for @areaChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose your area'**
  String get areaChoose;

  /// No description provided for @areaChooseNew.
  ///
  /// In en, this message translates to:
  /// **'Download a new area'**
  String get areaChooseNew;

  /// No description provided for @areaFindingLocation.
  ///
  /// In en, this message translates to:
  /// **'Finding your location...'**
  String get areaFindingLocation;

  /// No description provided for @areaUseMyLocation.
  ///
  /// In en, this message translates to:
  /// **'Use my location'**
  String get areaUseMyLocation;

  /// No description provided for @areaHowFar.
  ///
  /// In en, this message translates to:
  /// **'How far around?'**
  String get areaHowFar;

  /// No description provided for @areaEstimate.
  ///
  /// In en, this message translates to:
  /// **'About {tiles} map tiles (zoom {minZoom}-{maxZoom}), about {size}.'**
  String areaEstimate(int maxZoom, int minZoom, String size, int tiles);

  /// No description provided for @areaLargeNotice.
  ///
  /// In en, this message translates to:
  /// **'This area is large, so the most detailed map zoom is left out to keep the download small.'**
  String get areaLargeNotice;

  /// No description provided for @areaDownload.
  ///
  /// In en, this message translates to:
  /// **'Download area'**
  String get areaDownload;

  /// No description provided for @areaDownloadReplace.
  ///
  /// In en, this message translates to:
  /// **'Download and replace saved area'**
  String get areaDownloadReplace;

  /// No description provided for @areaWifiNote.
  ///
  /// In en, this message translates to:
  /// **'Use Wi-Fi if you can. Map data © OpenStreetMap contributors.'**
  String get areaWifiNote;

  /// No description provided for @areaProgress.
  ///
  /// In en, this message translates to:
  /// **'{percent}% · {size} saved'**
  String areaProgress(int percent, String size);

  /// No description provided for @areaTilesProgress.
  ///
  /// In en, this message translates to:
  /// **'Map tiles: {done} / {total}'**
  String areaTilesProgress(int done, int total);

  /// No description provided for @areaCancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get areaCancelDownload;

  /// No description provided for @areaCancelled.
  ///
  /// In en, this message translates to:
  /// **'Download cancelled. Nothing was changed.'**
  String get areaCancelled;

  /// No description provided for @areaSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloaded area'**
  String get areaSavedTitle;

  /// No description provided for @areaSavedRadius.
  ///
  /// In en, this message translates to:
  /// **'{label}, {km} km around'**
  String areaSavedRadius(int km, String label);

  /// No description provided for @areaSavedOn.
  ///
  /// In en, this message translates to:
  /// **'Saved on {date}'**
  String areaSavedOn(String date);

  /// No description provided for @areaRowMap.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get areaRowMap;

  /// No description provided for @areaRowMapValue.
  ///
  /// In en, this message translates to:
  /// **'{tiles} tiles (zoom {minZoom}-{maxZoom})'**
  String areaRowMapValue(int maxZoom, int minZoom, int tiles);

  /// No description provided for @areaRowMapMissing.
  ///
  /// In en, this message translates to:
  /// **'{value}, {missing} missing'**
  String areaRowMapMissing(String missing, String value);

  /// No description provided for @areaRowShelters.
  ///
  /// In en, this message translates to:
  /// **'Shelters'**
  String get areaRowShelters;

  /// No description provided for @areaRowBlockedRoads.
  ///
  /// In en, this message translates to:
  /// **'Blocked roads'**
  String get areaRowBlockedRoads;

  /// No description provided for @areaRowSafetyTips.
  ///
  /// In en, this message translates to:
  /// **'Safety tips'**
  String get areaRowSafetyTips;

  /// No description provided for @areaRowTopics.
  ///
  /// In en, this message translates to:
  /// **'Emergency topics'**
  String get areaRowTopics;

  /// No description provided for @areaRowDepthModel.
  ///
  /// In en, this message translates to:
  /// **'Depth model'**
  String get areaRowDepthModel;

  /// No description provided for @areaDepthSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved ({size})'**
  String areaDepthSaved(String size);

  /// No description provided for @areaDepthPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Saved, but it is a placeholder. You will pick the water depth by hand.'**
  String get areaDepthPlaceholder;

  /// No description provided for @areaDepthMissing.
  ///
  /// In en, this message translates to:
  /// **'Not available. You will pick the water depth by hand.'**
  String get areaDepthMissing;

  /// No description provided for @areaShowMap.
  ///
  /// In en, this message translates to:
  /// **'Show offline map'**
  String get areaShowMap;

  /// No description provided for @areaHideMap.
  ///
  /// In en, this message translates to:
  /// **'Hide offline map'**
  String get areaHideMap;

  /// No description provided for @areaDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete downloaded area'**
  String get areaDelete;

  /// No description provided for @areaDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete downloaded area?'**
  String get areaDeleteTitle;

  /// No description provided for @areaDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The saved map, shelter list, blocked roads, safety tips, topics and depth model will be removed from this phone. You can download them again later.'**
  String get areaDeleteBody;

  /// No description provided for @areaDeleted.
  ///
  /// In en, this message translates to:
  /// **'Downloaded area deleted. {size} freed.'**
  String areaDeleted(String size);

  /// No description provided for @areaDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the area. Try again.'**
  String get areaDeleteFailed;

  /// No description provided for @areaSavedShelters.
  ///
  /// In en, this message translates to:
  /// **'Saved shelters ({count})'**
  String areaSavedShelters(int count);

  /// No description provided for @areaNoShelters.
  ///
  /// In en, this message translates to:
  /// **'No shelters in this area.'**
  String get areaNoShelters;

  /// No description provided for @areaShelterSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{address}\n{count} free places · {status} (when saved)'**
  String areaShelterSubtitle(String address, int count, String status);

  /// No description provided for @areaSavedRoads.
  ///
  /// In en, this message translates to:
  /// **'Saved blocked roads ({count})'**
  String areaSavedRoads(int count);

  /// No description provided for @areaNoRoads.
  ///
  /// In en, this message translates to:
  /// **'No blocked roads in this area.'**
  String get areaNoRoads;

  /// No description provided for @floodTierClosedAll.
  ///
  /// In en, this message translates to:
  /// **'Closed to All Vehicles'**
  String get floodTierClosedAll;

  /// No description provided for @floodTierClosedLight.
  ///
  /// In en, this message translates to:
  /// **'Closed to Light Vehicles / 4WD Only'**
  String get floodTierClosedLight;

  /// No description provided for @floodTierOneLane.
  ///
  /// In en, this message translates to:
  /// **'One Lane Flooded / Caution'**
  String get floodTierOneLane;

  /// No description provided for @floodTierPassable.
  ///
  /// In en, this message translates to:
  /// **'Passable / Receded'**
  String get floodTierPassable;

  /// No description provided for @floodCountClosedAll.
  ///
  /// In en, this message translates to:
  /// **'Closed to All'**
  String get floodCountClosedAll;

  /// No description provided for @floodCountClosedLight.
  ///
  /// In en, this message translates to:
  /// **'Light Vehicles Blocked'**
  String get floodCountClosedLight;

  /// No description provided for @floodCountOneLane.
  ///
  /// In en, this message translates to:
  /// **'One Lane'**
  String get floodCountOneLane;

  /// No description provided for @floodCountReceded.
  ///
  /// In en, this message translates to:
  /// **'Receded'**
  String get floodCountReceded;

  /// No description provided for @floodTypeFlash.
  ///
  /// In en, this message translates to:
  /// **'Flash Flood'**
  String get floodTypeFlash;

  /// No description provided for @floodTypeRiver.
  ///
  /// In en, this message translates to:
  /// **'River Overflow'**
  String get floodTypeRiver;

  /// No description provided for @floodTypeTidal.
  ///
  /// In en, this message translates to:
  /// **'Tidal Flood'**
  String get floodTypeTidal;

  /// No description provided for @floodTypeStanding.
  ///
  /// In en, this message translates to:
  /// **'Standing/Receding Water'**
  String get floodTypeStanding;

  /// No description provided for @floodTrendRising.
  ///
  /// In en, this message translates to:
  /// **'Rising'**
  String get floodTrendRising;

  /// No description provided for @floodTrendStable.
  ///
  /// In en, this message translates to:
  /// **'Stable'**
  String get floodTrendStable;

  /// No description provided for @floodTrendReceding.
  ///
  /// In en, this message translates to:
  /// **'Receding'**
  String get floodTrendReceding;

  /// No description provided for @floodDepthAnkle.
  ///
  /// In en, this message translates to:
  /// **'Ankle'**
  String get floodDepthAnkle;

  /// No description provided for @floodDepthKnee.
  ///
  /// In en, this message translates to:
  /// **'Knee'**
  String get floodDepthKnee;

  /// No description provided for @floodDepthWaist.
  ///
  /// In en, this message translates to:
  /// **'Waist'**
  String get floodDepthWaist;

  /// No description provided for @floodDepthAboveWaist.
  ///
  /// In en, this message translates to:
  /// **'Above waist'**
  String get floodDepthAboveWaist;

  /// No description provided for @floodCategoryFederal.
  ///
  /// In en, this message translates to:
  /// **'Federal (FT)'**
  String get floodCategoryFederal;

  /// No description provided for @floodCategoryState.
  ///
  /// In en, this message translates to:
  /// **'State (J)'**
  String get floodCategoryState;

  /// No description provided for @floodStageActive.
  ///
  /// In en, this message translates to:
  /// **'Active Flood'**
  String get floodStageActive;

  /// No description provided for @floodStageMonitoring.
  ///
  /// In en, this message translates to:
  /// **'Monitoring'**
  String get floodStageMonitoring;

  /// No description provided for @floodStageReceding.
  ///
  /// In en, this message translates to:
  /// **'Receding'**
  String get floodStageReceding;

  /// No description provided for @floodStageReopened.
  ///
  /// In en, this message translates to:
  /// **'Reopened'**
  String get floodStageReopened;

  /// No description provided for @floodSourceOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official JKR'**
  String get floodSourceOfficial;

  /// No description provided for @floodSourceResponder.
  ///
  /// In en, this message translates to:
  /// **'Responder Verified'**
  String get floodSourceResponder;

  /// No description provided for @floodSourceResident.
  ///
  /// In en, this message translates to:
  /// **'Resident Pending'**
  String get floodSourceResident;

  /// No description provided for @floodFilterType.
  ///
  /// In en, this message translates to:
  /// **'Flood type'**
  String get floodFilterType;

  /// No description provided for @floodFilterDistrict.
  ///
  /// In en, this message translates to:
  /// **'District'**
  String get floodFilterDistrict;

  /// No description provided for @floodFilterTrend.
  ///
  /// In en, this message translates to:
  /// **'Water trend'**
  String get floodFilterTrend;

  /// No description provided for @floodFilterCategory.
  ///
  /// In en, this message translates to:
  /// **'Road category'**
  String get floodFilterCategory;

  /// No description provided for @floodFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get floodFilterAll;

  /// No description provided for @floodFilterClear.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get floodFilterClear;

  /// No description provided for @floodFilterNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No roads match these filters.'**
  String get floodFilterNoMatch;

  /// No description provided for @floodWaterDepth.
  ///
  /// In en, this message translates to:
  /// **'Water depth: {depth}'**
  String floodWaterDepth(String depth);

  /// No description provided for @floodOfficialDetour.
  ///
  /// In en, this message translates to:
  /// **'Official detour: {detour}'**
  String floodOfficialDetour(String detour);

  /// No description provided for @floodDetour.
  ///
  /// In en, this message translates to:
  /// **'Detour: {detour}'**
  String floodDetour(String detour);

  /// No description provided for @floodOfflineSaved.
  ///
  /// In en, this message translates to:
  /// **'Offline. Saved {time}.'**
  String floodOfflineSaved(String time);

  /// No description provided for @floodVoteCounts.
  ///
  /// In en, this message translates to:
  /// **'Residents: {still} still flooded, {receded} water receded'**
  String floodVoteCounts(String still, String receded);

  /// No description provided for @floodRecheck.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a responder to check again'**
  String get floodRecheck;

  /// No description provided for @floodVoteStill.
  ///
  /// In en, this message translates to:
  /// **'Still Flooded'**
  String get floodVoteStill;

  /// No description provided for @floodVoteReceded.
  ///
  /// In en, this message translates to:
  /// **'Water Receded'**
  String get floodVoteReceded;

  /// No description provided for @floodVoteThanks.
  ///
  /// In en, this message translates to:
  /// **'Thank you. Your answer was counted.'**
  String get floodVoteThanks;

  /// No description provided for @floodVoteOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline: your answer is saved and will be sent later.'**
  String get floodVoteOffline;

  /// No description provided for @floodVoteAlready.
  ///
  /// In en, this message translates to:
  /// **'You already answered for this road update.'**
  String get floodVoteAlready;

  /// No description provided for @floodVoteUpdated.
  ///
  /// In en, this message translates to:
  /// **'This road was just updated. Check the new status first.'**
  String get floodVoteUpdated;

  /// No description provided for @floodVoteFailed.
  ///
  /// In en, this message translates to:
  /// **'Your answer was not accepted. Sign in as a resident and try again.'**
  String get floodVoteFailed;

  /// No description provided for @floodFormPassability.
  ///
  /// In en, this message translates to:
  /// **'Who can still pass? (your estimate)'**
  String get floodFormPassability;

  /// No description provided for @floodFormDepth.
  ///
  /// In en, this message translates to:
  /// **'Water depth'**
  String get floodFormDepth;

  /// No description provided for @floodFormRouteNumber.
  ///
  /// In en, this message translates to:
  /// **'Route number (optional)'**
  String get floodFormRouteNumber;

  /// No description provided for @floodFormKm.
  ///
  /// In en, this message translates to:
  /// **'KM or landmark (optional)'**
  String get floodFormKm;

  /// No description provided for @floodFormCategory.
  ///
  /// In en, this message translates to:
  /// **'Road category (optional)'**
  String get floodFormCategory;

  /// No description provided for @floodDuplicateTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm Existing Flood Report'**
  String get floodDuplicateTitle;

  /// No description provided for @floodDuplicateBody.
  ///
  /// In en, this message translates to:
  /// **'{road} is already reported about {metres} m from you. If it is the same road, confirm that report instead of sending a new one.'**
  String floodDuplicateBody(String road, String metres);

  /// No description provided for @floodDuplicateUnverified.
  ///
  /// In en, this message translates to:
  /// **'A road that is waiting for verification'**
  String get floodDuplicateUnverified;

  /// No description provided for @floodDuplicateOther.
  ///
  /// In en, this message translates to:
  /// **'Different road, send my report'**
  String get floodDuplicateOther;

  /// No description provided for @routeCautionRoad.
  ///
  /// In en, this message translates to:
  /// **'Drive with care on {road}: {details}'**
  String routeCautionRoad(String road, String details);

  /// No description provided for @routeSaferVehicle.
  ///
  /// In en, this message translates to:
  /// **'Light vehicles cannot pass {roads}. Only a 4WD or other high-clearance vehicle can.'**
  String routeSaferVehicle(String roads);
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
