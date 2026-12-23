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
  String get navHome => 'Home';

  @override
  String get navNearby => 'Nearby';

  @override
  String get navAsk => 'Ask';

  @override
  String get navSync => 'Sync';

  @override
  String get navProfile => 'Profile';

  @override
  String get signUp => 'Sign Up';

  @override
  String get signIn => 'Sign In';

  @override
  String get greeting => 'We\'re here for you';

  @override
  String get greetingSubtitle => 'Stay informed and get help when you need it.';

  @override
  String get sosButton => 'SOS - REQUEST HELP';

  @override
  String get quickActions => 'Quick actions';

  @override
  String get actionPhotoDepth => 'Photo depth';

  @override
  String get actionPhotoDepthSubtitle => 'Report flood depth';

  @override
  String get actionNearbyShelters => 'Nearby shelters';

  @override
  String get actionNearbySheltersSubtitle => 'Find a safe place';

  @override
  String get actionReportRoad => 'Report a road';

  @override
  String get actionReportRoadSubtitle => 'Report blocked roads';

  @override
  String get actionAskBantu => 'Ask Bantu';

  @override
  String get actionAskBantuSubtitle => 'Get emergency guidance';

  @override
  String get nonCriticalHint =>
      'If the situation is not critical, please proceed to your nearest PPS (temporary relief centre).';

  @override
  String get checkingConnection => 'Checking connection...';

  @override
  String itemsWaitingToSend(int count) {
    return '$count items waiting to send';
  }

  @override
  String get noAnnouncements => 'No announcements available.';

  @override
  String get unableToLoadAnnouncements => 'Unable to load announcements.';

  @override
  String get showingLastSavedAnnouncement =>
      'Showing the last saved announcement. Connect to the internet to receive updates.';

  @override
  String get retry => 'Retry';

  @override
  String get activeEmergencyRequest => 'Active emergency request';

  @override
  String lastKnownEta(String eta) {
    return 'Last-known ETA: $eta';
  }

  @override
  String get lastSavedTracking =>
      'Showing last saved tracking information. Live updates are temporarily unavailable.';

  @override
  String get smsUpdate => 'SMS update';

  @override
  String get viewRequest => 'View request';

  @override
  String get statusOnline => 'Online';

  @override
  String get statusOffline => 'Offline';

  @override
  String get noItemsWaiting => 'No items waiting to send';

  @override
  String lastSync(String time) {
    return 'Last sync: $time';
  }

  @override
  String get allDataSynced => 'All data synced';

  @override
  String itemsWaitingToSync(int count) {
    return '$count item(s) waiting to sync';
  }

  @override
  String get offlineModeCached => 'Offline Mode - Showing Cached Cases';

  @override
  String get fromCoordinators => 'From Coordinators';

  @override
  String get announcementOffline => 'Offline';

  @override
  String get nearbyTitle => 'Nearby';

  @override
  String get openShelters => 'Open Shelters';

  @override
  String freePlaces(int count) {
    return '$count free places';
  }

  @override
  String distanceKm(String distance) {
    return '$distance km away';
  }

  @override
  String get noOpenShelters => 'No open shelters found nearby.';

  @override
  String get blockedRoads => 'Blocked Roads';

  @override
  String get noBlockedRoads => 'No blocked roads reported recently.';

  @override
  String verifiedAgo(String time) {
    return 'Verified $time';
  }

  @override
  String get reportBlockedRoad => 'Report a Blocked Road';

  @override
  String get reportBlockedRoadTitle => 'Report a Blocked Road';

  @override
  String locationCaptured(String lat, String lng) {
    return 'Location captured: $lat, $lng';
  }

  @override
  String get fetchingGps => 'Fetching GPS location...';

  @override
  String get locationUnavailable => 'Location not available';

  @override
  String get roadNameLabel => 'Road Name *';

  @override
  String get roadNameHint => 'e.g. Jalan Kebun';

  @override
  String get additionalNotes => 'Additional Notes';

  @override
  String get additionalNotesHint => 'e.g. Flood water 1m high, tree fallen';

  @override
  String get takePhotoOptional => 'Take a Photo (Optional)';

  @override
  String get photoAttached => 'Photo Attached';

  @override
  String get submitReport => 'Submit Report';

  @override
  String get roadNameRequired => 'Please enter a road name.';

  @override
  String get waitingForGps => 'Waiting for GPS location... Please try again.';

  @override
  String get reportSubmitted => 'Report submitted successfully!';

  @override
  String get reportSavedOffline =>
      'Offline: Report saved locally and will sync later.';

  @override
  String get emergencyGuidesTitle => 'Emergency Guides';

  @override
  String get availableOffline => 'Available Offline';

  @override
  String get guideDetails => 'Guide Details';

  @override
  String get availableOfflineBadge => 'Available offline';

  @override
  String get noTopicsFound => 'No topics found.';

  @override
  String get topicFoodSafetyTitle => 'Food Safety During Floods';

  @override
  String get topicFoodSafetyContent =>
      '1. Throw away any food that has come into contact with floodwater.\n2. Wash all cans and packages with soap and clean water before opening.\n3. Cook food thoroughly and eat it while it is still hot.\n4. Boil water before drinking if bottled water is unavailable.\n5. Keep food covered to prevent contamination.';

  @override
  String get topicFirstAidTitle => 'Basic First Aid';

  @override
  String get topicFirstAidContent =>
      '1. Ensure the scene is safe before helping.\n2. Check for responsiveness and breathing.\n3. If not breathing, call emergency services and begin CPR if trained.\n4. Stop bleeding by applying firm pressure with a clean cloth.\n5. Keep the injured person warm and calm.';

  @override
  String get topicPetsTitle => 'Pets During Evacuation';

  @override
  String get topicPetsContent =>
      '1. Do not leave pets behind if you evacuate.\n2. Bring a pet carrier, leash, and food.\n3. Not all shelters accept pets, so check in advance.\n4. Keep pets away from floodwater as it may contain harmful bacteria.\n5. Ensure pets have identification tags.';

  @override
  String get topicEvacuationTitle => 'Evacuation Guide';

  @override
  String get topicEvacuationContent =>
      '1. Listen to official announcements and alerts.\n2. Prepare a \'Go-Bag\' with essentials (ID, meds, money, water).\n3. Turn off electricity and gas before leaving.\n4. Do not walk or drive through floodwater.\n5. Follow designated evacuation routes to the nearest shelter.';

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
  String get profileDownloadMyAreaTitle => 'Download my area';

  @override
  String get profileDownloadMyAreaSubtitle =>
      'Save map, shelters and safety tips for offline use';

  @override
  String get profileEmergencyContactsTitle => 'Emergency contacts';

  @override
  String get profileEmergencyContactsSubtitle =>
      'Add, edit or delete people to contact';

  @override
  String get profileAccessibilityTitle => 'Accessibility & privacy';

  @override
  String get profileAccessibilitySubtitle =>
      'Text size, voice help and location sharing';

  @override
  String get emergencyHelplinesTitle => 'Flood Emergency Helplines';

  @override
  String get emergencyHelplinesSubtitle =>
      'NADMA, Bomba, APM, medical & district control (offline)';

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
}
