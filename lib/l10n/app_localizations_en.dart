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

  @override
  String get commonTryAgain => 'Try again';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonClose => 'Close';

  @override
  String get commonYourLocation => 'Your location';

  @override
  String get commonRescueTeam => 'Rescue team';

  @override
  String get commonCaseId => 'Case ID';

  @override
  String get commonLocationOff => 'Location Sharing is off';

  @override
  String get commonOpenSettings => 'Open settings';

  @override
  String get commonPleaseSignIn => 'Please sign in first.';

  @override
  String get welcomeShelterManagerLogin => 'Shelter Manager Login';

  @override
  String get signInTitle => 'Welcome Back';

  @override
  String get signInIntro =>
      'Enter your registered +60 mobile number to receive a 6-digit login code.';

  @override
  String get authPhoneLabel => 'Phone Number *';

  @override
  String get signInNoAccount =>
      'No account was found for this phone number. Please sign up first.';

  @override
  String get signInSignUpLink => 'Sign up';

  @override
  String get authSendCode => 'Send Verification Code';

  @override
  String authSendCodeFailed(String error) {
    return 'Failed to send OTP: $error';
  }

  @override
  String get signUpTitle => 'Create Resident Account';

  @override
  String get signUpIntro =>
      'Enter your details below. We will send a 6-digit SMS code to verify your +60 number.';

  @override
  String get signUpFullNameLabel => 'Full Name *';

  @override
  String get signUpFullNameHint => 'e.g. Ahmad bin Abdullah';

  @override
  String get signUpAddressLabel => 'Home Address *';

  @override
  String get signUpAddressHint =>
      'No. 12, Jalan Kempas, 81200 Johor Bahru, Johor';

  @override
  String get signUpNameRequired => 'Full name is required';

  @override
  String get signUpNameTooShort => 'Full name must be at least 3 characters';

  @override
  String get signUpAddressRequired => 'Home address is required';

  @override
  String get signUpAddressIncomplete => 'Please enter a complete home address';

  @override
  String get otpTitle => 'Verify Phone Number';

  @override
  String get otpHeading => 'Enter Verification Code';

  @override
  String otpInstruction(String phone) {
    return 'Enter the 6-digit SMS code sent to $phone';
  }

  @override
  String get otpEnterCode => 'Please enter the 6-digit OTP code';

  @override
  String get otpVerifyDashboard => 'Verify and Enter Dashboard';

  @override
  String get otpVerifyContinue => 'Verify & Continue';

  @override
  String get otpResending => 'Resending code...';

  @override
  String otpResendIn(String seconds) {
    return 'Resend code in ${seconds}s';
  }

  @override
  String get otpResendPrompt => 'Didn\'t receive a code? Resend OTP';

  @override
  String otpCodeSent(String phone) {
    return 'New verification code sent to $phone';
  }

  @override
  String otpResendFailed(String error) {
    return 'Failed to resend OTP: $error';
  }

  @override
  String otpVerifyFailed(String error) {
    return 'Verification failed: $error';
  }

  @override
  String get otpSaveDetailsFailed =>
      'Your account was verified, but we couldn\'t save your details. Please try signing up again.';

  @override
  String get hhProfileTitle => 'Your household';

  @override
  String get hhProfileIntro =>
      'Tell us about the people in your household so we can better understand your assistance needs.';

  @override
  String get hhProfileMattersTitle => 'Your information matters';

  @override
  String get hhProfileMattersBody =>
      'Your household information can help responders understand your assistance during a flood emergency.';

  @override
  String get hhProfileSignInNotice =>
      'Please sign in to save your household profile. Your current form details will remain available while you stay on this screen.';

  @override
  String get hhProfileSaveButton => 'Save Household Profile';

  @override
  String get hhProfileSaved => 'Household profile saved successfully!';

  @override
  String get hhProfileSignInBeforeSave =>
      'Please sign in before saving your household profile.';

  @override
  String hhProfileLoadFailed(String error) {
    return 'Could not load household profile: $error';
  }

  @override
  String hhProfileSaveFailed(String error) {
    return 'Could not save household profile: $error';
  }

  @override
  String get hhFormMembersTitle => 'Household Members';

  @override
  String get hhFormMembersQuestion => 'How many people belong to each group?';

  @override
  String get hhFormAdultsRange => 'Age 18–59';

  @override
  String get hhFormElderlyRange => 'Age 60 and above';

  @override
  String get hhFormChildrenRange => 'Below age 18';

  @override
  String get hhFormDisabledRange => 'People requiring additional support';

  @override
  String get hhFormMedicalTitle => 'Medical Notes';

  @override
  String get hhFormMedicalHelp =>
      'Include medical conditions, allergies, or medication needs.';

  @override
  String get hhFormMedicalHint => 'Enter medical information here...';

  @override
  String get hhFormMobilityTitle => 'Mobility Notes';

  @override
  String get hhFormMobilityHelp =>
      'Include mobility difficulties or special assistance requirements.';

  @override
  String get hhFormMobilityHint => 'Enter mobility information here...';

  @override
  String get dashNonCriticalHint =>
      'If the situation is not critical, please proceed to your nearest PPS (temporary relief centre).';

  @override
  String get dashAnnouncementsEmpty => 'No announcements available yet.';

  @override
  String get dashAnnouncementsSavedNotice =>
      'Showing the last saved announcement. Connect to the internet to receive updates.';

  @override
  String dashItemsWaitingBanner(int count) {
    return '$count items waiting to send';
  }

  @override
  String get nearbyNoSheltersOffline => 'No shelters available offline.';

  @override
  String get nearbyBlockedRoadsLoadFailed =>
      'Unable to load blocked roads. Please try again later.';

  @override
  String get nearbyNoVerifiedBlockedRoads =>
      'No verified blocked roads available.';

  @override
  String get nearbyVerificationTimeUnavailable =>
      'Verification time unavailable';

  @override
  String nearbyVerifiedAt(String time) {
    return 'Verified: $time (local time)';
  }

  @override
  String nearbyKmAway(String distance) {
    return '$distance km away';
  }

  @override
  String nearbyFreePlaces(int count) {
    return '$count free places';
  }

  @override
  String get reportLocationServicesOff => 'Location services are disabled.';

  @override
  String get reportLocationPermissionDenied => 'Location permissions denied.';

  @override
  String reportLocationFailed(String error) {
    return 'Could not get location: $error';
  }

  @override
  String get reportSignInAgain => 'Sign in again to report a blocked road.';

  @override
  String get reportPhotoNotSent => ' The photo could not be sent.';

  @override
  String reportSubmittedPending(String photoNote) {
    return 'Report submitted. It is pending verification.$photoNote';
  }

  @override
  String reportNotAccepted(String message) {
    return 'Report was not accepted: $message';
  }

  @override
  String reportSavedOfflineNote(String photoNote) {
    return 'Offline: Report saved locally and will sync later.$photoNote';
  }

  @override
  String reportSaveFailed(String error) {
    return 'Failed to save report: $error';
  }

  @override
  String get routeTitle => 'Safest Evacuation Route';

  @override
  String get routeRefresh => 'Refresh route';

  @override
  String get routeNoOpenShelters => 'No open shelters available to route to.';

  @override
  String routeComputeFailed(String error) {
    return 'Could not compute route: $error';
  }

  @override
  String get routeOpenMapsFailed => 'Could not open Google Maps.';

  @override
  String routeTo(String name) {
    return 'To: $name';
  }

  @override
  String get routeDefaultStartNotice =>
      'Your location is unavailable, so this route starts from a default point. Turn on location and refresh.';

  @override
  String get routeOfflineFallback =>
      'Offline fallback: showing straight-line distance. Verify road conditions as you travel.';

  @override
  String routeNoClearDetour(String roads) {
    return 'No fully clear detour found. Route passes near $roads.';
  }

  @override
  String routeAvoiding(String roads) {
    return 'Avoiding blocked road(s): $roads.';
  }

  @override
  String get routeNoBlockedRoads =>
      'No reported blocked roads along this route.';

  @override
  String get routeOpenInMaps => 'Open in Google Maps';

  @override
  String get a11yHeading => 'Make ResQFlood easier to use';

  @override
  String get a11yIntro =>
      'Adjust text size, enable spoken assistance, and control whether your location can be shared.';

  @override
  String get a11yLargeText => 'Large Text';

  @override
  String get a11yLargeTextSubtitle => 'Increase text size throughout the app.';

  @override
  String get a11yVoiceHelp => 'Voice Help';

  @override
  String get a11yVoiceHelpSubtitle =>
      'Enable spoken assistance and instructions.';

  @override
  String get a11yVoiceWelcome => 'Welcome to ResQFlood. Voice help is enabled.';

  @override
  String get a11yTestVoice => 'Test voice help';

  @override
  String get a11yLocationSharing => 'Location Sharing';

  @override
  String get a11yLocationSharingSubtitle =>
      'Allow your location to be included in share links.';

  @override
  String get a11yLocationSharingOffNote =>
      'When Location Sharing is off, your location will not be included when creating a share link.';

  @override
  String get a11ySaveFailed => 'Unable to save this setting. Please try again.';

  @override
  String get contactsTitle => 'Emergency contacts';

  @override
  String get contactsIntro =>
      'People we should contact about you during a flood emergency.';

  @override
  String get contactsAdd => 'Add contact';

  @override
  String get contactsEditTitle => 'Edit contact';

  @override
  String get contactsEmpty =>
      'No emergency contacts yet.\nTap \"Add contact\" to add one.';

  @override
  String get contactsMoreOptions => 'More options';

  @override
  String get contactsRelationshipOptional => 'Relationship (optional)';

  @override
  String get contactsOfflineTitle => 'Showing your saved copy';

  @override
  String get contactsOfflineBody =>
      'You seem to be offline. Pull down to refresh. Changes need an internet connection.';

  @override
  String get contactsLoadFailed =>
      'Could not load your emergency contacts. Check your internet connection and try again.';

  @override
  String get contactsDuplicatePhone =>
      'This phone number is already in your contacts.';

  @override
  String get contactsSignInRequired =>
      'Please sign in to manage emergency contacts.';

  @override
  String contactsAdded(String name) {
    return '$name added.';
  }

  @override
  String contactsUpdated(String name) {
    return '$name updated.';
  }

  @override
  String contactsDeleted(String name) {
    return '$name deleted.';
  }

  @override
  String get contactsAddFailed =>
      'Could not add the contact. Check your internet connection and try again.';

  @override
  String get contactsSaveFailed =>
      'Could not save your changes. Check your internet connection and try again.';

  @override
  String get contactsDeleteFailed =>
      'Could not delete the contact. Check your internet connection and try again.';

  @override
  String get contactsDeleteTitle => 'Delete contact?';

  @override
  String contactsDeleteBody(String name) {
    return '$name will be removed from your list.';
  }

  @override
  String contactsChosenCount(int chosen, int total) {
    return '$chosen of $total chosen';
  }

  @override
  String get contactsChooseAll => 'Choose all';

  @override
  String get contactsClearAll => 'Clear all';

  @override
  String get contactsSendSafeCheckIn => 'Send Safe Check-In';

  @override
  String get contactsCheckInHelp =>
      'Tick the contacts, then send. They get a message that you are safe, with your coordinates. If your battery drops to 10% or lower during an active SOS request, your last known location is sent to all your contacts automatically.';

  @override
  String get contactsChooseFirst => 'Choose at least one contact first.';

  @override
  String contactsCheckInOpened(int count) {
    return 'Safe Check-In is ready for $count contact(s). Press Send in your SMS app.';
  }

  @override
  String contactsCheckInQueued(int count) {
    return 'You are offline. Safe Check-In for $count contact(s) is saved and will open in your SMS app when you are online.';
  }

  @override
  String get contactsCheckInSmsUnavailable =>
      'Your SMS app could not open. Safe Check-In is saved and will be tried again.';

  @override
  String get contactsCheckInSharingOff =>
      'Location Sharing is turned off in Settings.';

  @override
  String get contactsCheckInNoLocation =>
      'Could not get your location right now. Try again.';

  @override
  String get contactsCheckInFailed =>
      'Could not send your Safe Check-In. Please try again.';

  @override
  String get chatSuggestBleeding => 'How do I stop bleeding?';

  @override
  String get chatSuggestEvacuate => 'When should we evacuate?';

  @override
  String get chatSuggestFood => 'Is flood food safe?';

  @override
  String get chatSuggestPets => 'Pet safety during flood';

  @override
  String get chatSubtitle =>
      'Ask flood safety questions grounded in approved emergency procedures.';

  @override
  String get chatAssistantTitle => 'AI Flood Safety Assistant';

  @override
  String get chatAssistantIntro =>
      'Ask in English or Bahasa Melayu about first aid, evacuation, food & water safety, or pets.';

  @override
  String get chatChecking => 'Checking approved procedures...';

  @override
  String get chatOpenSavedTopics => 'Open Saved Topics';

  @override
  String get chatInputHint => 'Ask in English or Bahasa Melayu...';

  @override
  String get chatTabTitle => 'Ask ResQFlood';

  @override
  String get chatSavedTopics => 'Saved Topics';

  @override
  String get chatAskAi => 'Ask the AI';

  @override
  String get chatOfflineMode => 'Offline Mode';

  @override
  String chatApprovedGuide(String topic) {
    return 'Approved Guide: $topic';
  }

  @override
  String chatErrorGeneric(String error) {
    return 'Something went wrong: $error';
  }

  @override
  String get syncTitle => 'Sync Status';

  @override
  String get syncAllCaughtUp => 'All caught up';

  @override
  String syncItemsWaiting(int count) {
    return '$count item(s) waiting to send';
  }

  @override
  String get syncWillSendWhenOnline =>
      'Your saved submissions will be sent when a connection is available.';

  @override
  String get syncNow => 'Sync Now';

  @override
  String get syncCompleted => 'Sync check completed.';

  @override
  String get syncFailed => 'Sync could not be completed. Please try again.';

  @override
  String get syncAcknowledgedLoadFailed =>
      'Acknowledged requests could not be loaded. Pull down to retry.';

  @override
  String get syncNoAcknowledged => 'No acknowledged requests yet.';

  @override
  String get syncWaitingToSend => 'Waiting to Send';

  @override
  String syncSubmittedOn(String date) {
    return 'Submitted $date';
  }

  @override
  String get queueEmergencyRequest => 'Emergency request';

  @override
  String get queueQuickUpdate => 'Quick update';

  @override
  String get queueRoadReport => 'Road report';

  @override
  String get queueOfflineSubmission => 'Offline submission';

  @override
  String get queueSavedOnDevice => 'Saved on this device';

  @override
  String get queueRetryNeeded => 'Retry needed';

  @override
  String get queueNothingWaiting => 'Nothing is waiting to send.';

  @override
  String queueSavedOn(String date) {
    return 'Saved $date';
  }

  @override
  String get smsUpdateTitle => 'Emergency SMS update';

  @override
  String get smsUpdateIntro =>
      'Send an update to the flood coordinators by SMS. This works without mobile data, but needs cellular signal.';

  @override
  String get smsUpdateNoNumberTitle => 'Coordinator number not set';

  @override
  String get smsUpdateNoNumberBody =>
      'No coordinator SMS number is configured in this app, so the SMS app cannot be opened. Call 999 if you are in danger.';

  @override
  String get smsUpdateTo => 'To: Flood coordinators';

  @override
  String get smsUpdateFindingCase => 'Finding your active case...';

  @override
  String get smsUpdateNoCase =>
      'No active case found. Type the case ID from your SOS confirmation screen.';

  @override
  String get smsUpdateGettingGps => 'Getting your GPS location...';

  @override
  String get smsUpdateRefreshGps => 'Refresh GPS';

  @override
  String get smsUpdateGpsUnavailable => 'GPS unavailable';

  @override
  String smsUpdateGpsUnavailableBody(String reason) {
    return '$reason The SMS will say \"GPS: Unavailable\". Add your location in the note below.';
  }

  @override
  String smsUpdateLastKnown(String reason) {
    return 'Last known location. $reason';
  }

  @override
  String smsUpdateCurrentLocation(String meters) {
    return 'Current location, about $meters m';
  }

  @override
  String get smsUpdateLocationOff => 'Location is turned off.';

  @override
  String get smsUpdateLocationNotAllowed =>
      'Location permission is not allowed.';

  @override
  String get smsUpdateGpsNotAvailable => 'Current GPS is not available.';

  @override
  String get smsUpdateEnterCaseId =>
      'Enter the case ID to see the SMS preview.';

  @override
  String get smsUpdateNoteLabel => 'Your update (optional)';

  @override
  String get smsUpdateNoteHint =>
      'Example: Water at chest level, 2 children with us.';

  @override
  String get smsUpdatePreview => 'SMS preview';

  @override
  String get smsUpdateOpenApp => 'Open SMS app';

  @override
  String get smsUpdateDisclaimer =>
      'You must press Send in your SMS app. SMS charges may apply. This app cannot confirm that the SMS was sent or delivered.';

  @override
  String get smsUpdateOpened =>
      'SMS app opened. Press Send in your SMS app. This app cannot confirm that the SMS was sent.';

  @override
  String smsUpdateNotSent(String message) {
    return '$message No SMS was sent.';
  }

  @override
  String get smsUpdateCouldNotOpen =>
      'Could not open the SMS app. No SMS was sent.';

  @override
  String get sosFormTitle => 'Request Emergency Help';

  @override
  String get sosFormTellUs => 'Tell us what is happening';

  @override
  String get sosFormDescribeIntro =>
      'Describe your situation in Bahasa Melayu or English. AI can auto-fill the help type and number of people for you.';

  @override
  String get sosFormDescribeLabel => 'Describe your situation';

  @override
  String get sosFormDescribeHint =>
      'e.g. Air naik paras pinggang, ada 4 orang termasuk warga emas perlukan bantuan pindah';

  @override
  String get sosFormDescribeFirst => 'Please describe what is happening first.';

  @override
  String get sosFormAnalyzing => 'Analyzing with AI...';

  @override
  String get sosFormAutoFill => 'Auto-Fill Details with AI';

  @override
  String get sosFormLocationLabel => 'Your location';

  @override
  String get sosFormLocationHint => 'Enter your address or current location';

  @override
  String get sosFormLocationRequired => 'Please enter your location.';

  @override
  String get sosFormTypeLabel => 'Help / Emergency type';

  @override
  String get sosFormPeopleLabel => 'Number of people affected';

  @override
  String get sosFormPeopleHint => 'Enter number of people';

  @override
  String get sosFormPeopleMin => 'Enter a number of at least 1.';

  @override
  String get sosFormWhoNeedsHelp => 'Who needs help?';

  @override
  String get sosFormWhoNeedsHelpIntro =>
      'Select everyone who needs help. Some chips may be selected from your household profile. You can change them.';

  @override
  String get sosFormMedicalNeeded => 'Medical assistance is needed';

  @override
  String get sosFormAiApplied =>
      'AI details confirmed and applied to your SOS request.';

  @override
  String get sosFormConfirmAi =>
      'Please confirm the AI summary details or switch to manual form before submitting.';

  @override
  String sosFormOriginalNote(String note) {
    return 'Original note: $note';
  }

  @override
  String get helpTypeEvacuation => 'Evacuation';

  @override
  String get helpTypeWalkingSupport => 'Walking Support';

  @override
  String get helpTypeWaterInside => 'Water Inside House';

  @override
  String get helpTypeFlooding => 'Flooding';

  @override
  String get helpTypeTrapped => 'Trapped';

  @override
  String get helpTypeMedical => 'Medical emergency';

  @override
  String get helpTypeOther => 'Other';

  @override
  String get aiSummaryTitle => 'AI Summary & Auto-Filled Details';

  @override
  String get aiSummaryConfirmedTitle => 'AI Details Confirmed';

  @override
  String get aiSummaryHelpType => 'Help Type';

  @override
  String get aiSummaryNumberOfPeople => 'Number of People';

  @override
  String get aiSummarySituation => 'Situation Summary';

  @override
  String get aiSummaryPeopleAffected => 'People Affected';

  @override
  String aiSummaryPeopleValue(int count) {
    return '$count person(s)';
  }

  @override
  String get aiSummaryPeopleMin => 'Please enter at least 1 person affected.';

  @override
  String get aiSummaryUpdate => 'Update Confirmed Details';

  @override
  String get aiSummaryConfirm => 'Confirm & Auto-Fill';

  @override
  String get aiSummarySwitchManual => 'Switch to manual form instead';

  @override
  String get depthTitle => 'Flood Photo & Water Depth';

  @override
  String get depthIntro =>
      'Take a photo of the flood water so responders can assess severity.';

  @override
  String get depthProcessing => 'Processing photo...';

  @override
  String get depthTakePhoto => 'Take Flood Photo';

  @override
  String get depthRetake => 'Retake Photo';

  @override
  String get depthEmptyFile => 'Selected image file is empty.';

  @override
  String get depthTooLargeBefore =>
      'Please choose an image smaller than 20 MB.';

  @override
  String get depthTooLargeAfter =>
      'Photo must be under 5 MB after compression.';

  @override
  String get depthNoPhoto => 'No photo was selected.';

  @override
  String depthLoadFailed(String error) {
    return 'Could not load photo ($error). Please try another image.';
  }

  @override
  String depthRecoverFailed(String error) {
    return 'Could not load recovered photo: $error';
  }

  @override
  String depthPreviewUnavailable(String error) {
    return 'Preview unavailable: $error';
  }

  @override
  String get depthAiUnavailable =>
      'AI depth estimate is not available right now (offline or unclear photo). Please select the water depth manually below.';

  @override
  String depthAiEstimated(String level, String range) {
    return 'AI estimated: $range ($level). This is only an estimate. Tap another option below to correct it.';
  }

  @override
  String get depthSelectDepth => 'Select water depth';

  @override
  String depthSelected(String description, String label, String range) {
    return 'Selected: $label ($range) — $description';
  }

  @override
  String get gpsServicesOff => 'Location services are off.';

  @override
  String get gpsPermissionDenied => 'Location permission was denied.';

  @override
  String get gpsPermissionBlocked =>
      'Location permission is blocked. Enable it in app settings.';

  @override
  String get gpsNoFreshLocation => 'Could not get a fresh location.';

  @override
  String get gpsRetry => 'Retry location';

  @override
  String gpsLatitude(String value) {
    return 'Latitude: $value';
  }

  @override
  String gpsLongitude(String value) {
    return 'Longitude: $value';
  }

  @override
  String gpsAccuracy(String meters) {
    return 'Accuracy: ±$meters m';
  }

  @override
  String get gpsUsingLastKnown => 'Using last known location';

  @override
  String gpsUsingLastKnownReason(String reason) {
    return 'Using last known location — $reason';
  }

  @override
  String gpsCaptured(String time) {
    return 'Captured: $time';
  }

  @override
  String get gpsGetting => 'Getting your current location…';

  @override
  String get gpsUnavailable => 'Location is unavailable.';

  @override
  String get gpsOpeningSettings => 'Opening settings…';

  @override
  String get sendGpsAttached => 'GPS attached';

  @override
  String get sendAddGps => 'Add GPS';

  @override
  String get sendOptionalPhoto => 'Optional photo';

  @override
  String get sendPhotoAttached => 'Photo attached';

  @override
  String get sendRemovePhoto => 'Remove photo';

  @override
  String get sendGpsReady => 'GPS coordinates ready for submission.';

  @override
  String get sendGpsCapturedConfirm =>
      'GPS captured. Confirm your written location too.';

  @override
  String get sendGpsUnavailableNote =>
      'GPS unavailable. You can still submit using your written location; the SMS will state GPS is unavailable.';

  @override
  String get sendLocationServicesDisabled => 'Location services are disabled.';

  @override
  String get sendLocationPermissionNotGranted =>
      'Location permission was not granted.';

  @override
  String get sendPhotoTooLarge => 'Choose an image below 20 MB.';

  @override
  String get sendPhotoCompressedTooLarge =>
      'The compressed photo must be below 5 MB.';

  @override
  String get sendPhotoAttachFailed =>
      'Could not attach this photo. Choose another image or continue without a photo.';

  @override
  String get sendSaving => 'Saving / sending...';

  @override
  String get sendSaveForSync => 'Save Rescue Request for Sync';

  @override
  String get sendRescueRequest => 'Send Rescue Request';

  @override
  String get sendSmsInstead => 'Send by SMS Instead';

  @override
  String get sendSmsAgain => 'Open SMS Again';

  @override
  String get sendNoNetwork =>
      'No network connection detected. SMS still requires cellular service and a configured agency recipient.';

  @override
  String sendCaseId(String id) {
    return 'Case ID: $id';
  }

  @override
  String get sendCaseLocked =>
      'This case is locked to the reviewed contents for safe retry. Later form edits will not change this case.';

  @override
  String get sendSaveNotConfirmed =>
      'Could not confirm that this request was saved locally. Keep this screen open and retry. Do not assume rescue services received it.';

  @override
  String get sendNetworkNowAvailable =>
      'A network connection is now available. Use Send Rescue Request instead. No SMS application was opened.';

  @override
  String get sendConnectivityUnknown =>
      'Could not check connectivity. Retry after the connection status is known. No SMS application was opened.';

  @override
  String sendLocalSaved(String id) {
    return 'Case $id was saved locally for internet sync.';
  }

  @override
  String sendLocalNotConfirmed(String id) {
    return 'Could not confirm a local save for case $id. No automatic internet retry is confirmed. Keep this screen open and retain the case ID.';
  }

  @override
  String sendNoSmsSent(String status) {
    return '$status No SMS has been sent by this app.';
  }

  @override
  String sendNoSmsNumber(String status) {
    return '$status No approved rescue SMS number is configured, so no SMS application was opened.';
  }

  @override
  String get sendOpenSmsTitle => 'Open SMS application?';

  @override
  String sendOpenSmsBody(String status) {
    return '$status\n\nYou must press Send in your SMS app. SMS charges may apply. Cellular service is required. This app cannot confirm SMS sending or delivery. The SMS will use the same case ID.';
  }

  @override
  String get sendOpenSmsButton => 'Open SMS';

  @override
  String sendSmsOpened(String id, String status) {
    return 'SMS application opened for case $id. Sending and delivery are not confirmed. $status';
  }

  @override
  String get sendSmsHandoffFailed =>
      'Could not complete the SMS handoff. Keep this screen open and verify the local save status. Do not assume an SMS was sent.';

  @override
  String get voiceTitle => 'Emergency Description';

  @override
  String get voiceHint =>
      'Describe your situation or tap the mic to speak (BM / EN)...';

  @override
  String get voiceLanguage => 'Voice Language:';

  @override
  String get voiceLanguageBm => 'BM (Bahasa Melayu)';

  @override
  String get voiceLanguageEn => 'EN (English)';

  @override
  String get voiceStop => 'Stop recording';

  @override
  String voiceRecord(String language) {
    return 'Record voice ($language)';
  }

  @override
  String get voiceListeningNow => 'Listening... speak now';

  @override
  String voiceListeningLang(String language) {
    return 'Listening ($language)... Speak now.';
  }

  @override
  String voiceLive(String text) {
    return 'Live: \"$text\"';
  }

  @override
  String get voiceNoSpeechTapMic =>
      'No speech detected. Please tap the mic and speak clearly.';

  @override
  String get voiceNoSpeechTryAgain =>
      'No speech detected. Tap the mic to try again.';

  @override
  String get voiceNoSpeechCloser =>
      'No speech detected. Please speak closer to the microphone.';

  @override
  String get voiceMicDenied =>
      'Microphone permission denied or speech service unavailable. Please enable mic access in Settings or type manually.';

  @override
  String get voiceMicDeniedAndroid =>
      'Microphone permission denied. Please allow mic access in Android Settings or type manually.';

  @override
  String voiceError(String error) {
    return 'Speech error ($error). You can type your message directly.';
  }

  @override
  String get sosConfirmTitle => 'Rescue request';

  @override
  String get sosConfirmSavedPending => 'Saved — confirmation pending';

  @override
  String get sosConfirmReceived => 'Request received by server';

  @override
  String get sosConfirmSavedBody =>
      'Your request is saved on this device. Server receipt has not been confirmed. It will be retried while you are signed in and the app is running.';

  @override
  String get sosConfirmReceivedBody =>
      'The ResQFlood server confirmed your request. This does not mean a responder has been assigned.';

  @override
  String get sosConfirmCaseIdHelp =>
      'Use this same case ID when contacting responders.';

  @override
  String get sosConfirmReturnHome => 'Return to Home';

  @override
  String get sosConfirmViewActive => 'View active request';

  @override
  String get trackTitle => 'Active Request';

  @override
  String get trackBeingTracked => 'Your request is being tracked';

  @override
  String get trackNoActive => 'You do not have an active emergency request.';

  @override
  String get trackCheckFailed =>
      'Unable to check your request. Retrying automatically...';

  @override
  String get trackIdUnavailable => 'The request ID is unavailable.';

  @override
  String get trackCancelled =>
      'Your request has been cancelled. The response team has been released.';

  @override
  String trackUpdateFailed(String error) {
    return 'Unable to update your request: $error';
  }

  @override
  String get trackCurrentStatus => 'CURRENT STATUS';

  @override
  String get trackLastKnownEtaHeading => 'LAST-KNOWN ETA';

  @override
  String trackLastUpdated(String time) {
    return 'Last updated: $time';
  }

  @override
  String get trackSavedInfoNotice =>
      'This is the last saved information. Live updates are temporarily unavailable.';

  @override
  String get trackLiveEtaMap => 'LIVE ETA MAP';

  @override
  String get trackRescueProgress => 'RESCUE PROGRESS';

  @override
  String get trackUpdating => 'Updating request...';

  @override
  String get trackIAmSafe => 'I Am Safe';

  @override
  String trackAcknowledgedActive(String value) {
    return 'Last-known ETA: $value';
  }

  @override
  String get stepperTitle => 'Request Progress';

  @override
  String get stepAcknowledged => 'Request Acknowledged';

  @override
  String get stepAcknowledgedDesc =>
      'Your emergency request has been acknowledged.';

  @override
  String get stepAssigned => 'Team Assigned';

  @override
  String get stepAssignedDesc => 'A response team has been assigned.';

  @override
  String get stepOnTheWay => 'On the Way';

  @override
  String get stepOnTheWayDesc =>
      'The response team is travelling to your location.';

  @override
  String get stepCompleted => 'Rescue Completed';

  @override
  String get stepCompletedDesc => 'The rescue operation has been completed.';

  @override
  String get stepWaiting => 'Waiting for update';

  @override
  String get stepTimeNotRecorded => 'Time not recorded';

  @override
  String get mapLocationUnavailable => 'Location unavailable';

  @override
  String get mapAppearsWhenGps =>
      'A map will appear when GPS coordinates are available from your device or the rescue team.';

  @override
  String get mapNotAvailable => 'Map not available';

  @override
  String get mapAppearsWhenAvailable =>
      'The map appears when your GPS location or the rescue team location is available.';

  @override
  String get mapCheckingTeam => 'Checking for the rescue team location...';

  @override
  String get mapTeamUnavailableTemp =>
      'Live team location is temporarily unavailable.';

  @override
  String get mapTeamNotShared =>
      'Your location is shown. The rescue team has not shared a live location yet.';

  @override
  String mapTeamUpdated(String time) {
    return 'Team location updated: $time';
  }

  @override
  String get mapTeamFetchFailed =>
      'Could not retrieve the latest team location.';

  @override
  String get etaNotAvailableYet => 'ETA not available yet';

  @override
  String get etaLessThanMinute => 'less than 1 min';

  @override
  String etaMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String etaLastKnown(String value) {
    return 'Last-known ETA: $value';
  }

  @override
  String etaAbout(String value) {
    return 'ETA: about $value';
  }

  @override
  String etaPlain(String value) {
    return 'ETA: $value';
  }

  @override
  String get etaOfflineSaved => 'Offline. Showing the last saved information.';

  @override
  String etaOfflineUpdated(String time) {
    return 'Offline. Last updated $time.';
  }

  @override
  String get etaEstimatedFromDistance =>
      'Estimated from distance. The team will confirm.';

  @override
  String get etaNoTeamAssigned =>
      'A rescue team has not been assigned yet. The team appears on the map once assigned.';

  @override
  String get etaTeamLocationNotYet =>
      'Rescue team location is not available yet.';

  @override
  String get etaTeamLocationNotYetYours =>
      'Rescue team location is not available yet. Your location is shown.';

  @override
  String etaTeamLastSeen(String time) {
    return 'Team location last seen $time.';
  }

  @override
  String etaTeamUpdated(String time) {
    return 'Team location updated $time.';
  }

  @override
  String get etaNoGps => 'Your GPS location is not available on this request.';

  @override
  String get safeNotYet => 'Not yet';

  @override
  String get safeTitle => 'I am safe';

  @override
  String get safeIntro =>
      'Choose what best describes your situation. This will update your active rescue request.';

  @override
  String get safeAtHome => 'Safe at Home';

  @override
  String get safeAtHomeDesc => 'I am safe and no longer need a rescue team.';

  @override
  String get safeAtHomeConfirmButton => 'Confirm I am safe at home';

  @override
  String get safeAtHomeDialogTitle => 'Confirm you are safe at home?';

  @override
  String get safeAtHomeDialogBody =>
      'Your rescue request will be cancelled and the assigned responder will be released.';

  @override
  String get safeYes => 'Yes, I am safe';

  @override
  String get safeArrivedPps => 'Arrived at PPS';

  @override
  String get safeArrivedPpsDesc =>
      'I have reached a temporary relief centre (PPS).';

  @override
  String get safeArrivedPpsConfirmButton => 'Confirm arrival at PPS';

  @override
  String get safeArrivedPpsDialogTitle => 'Confirm arrival at PPS?';

  @override
  String get safeArrivedPpsDialogBody =>
      'Your rescue request will be closed. You can then show your QR pass for shelter check-in.';

  @override
  String get safeConfirmArrival => 'Confirm arrival';

  @override
  String get qrTitle => 'PPS Shelter QR Pass';

  @override
  String get qrArrivalConfirmed => 'You have confirmed your arrival';

  @override
  String get qrShowToTeam => 'Show this QR pass to the PPS registration team.';

  @override
  String get qrKeepAvailable =>
      'Keep this pass available for shelter check-in.';

  @override
  String get qrPreparing => 'Preparing your personal shelter pass...';

  @override
  String get qrUnavailable => 'Your personal shelter pass is unavailable.';

  @override
  String get qrCheckConnection => 'Please check your connection and try again.';

  @override
  String get qrPersonalPass => 'Personal Shelter Pass';

  @override
  String get qrOfflineCached =>
      'Offline cached pass — online verification is required before shelter check-in.';

  @override
  String get qrShowToRegistration =>
      'Show this QR code to the shelter registration team.';

  @override
  String qrHouseholdSize(int count) {
    return 'Household size: $count';
  }

  @override
  String get qrRefresh => 'Refresh pass';

  @override
  String get qrDisclaimer =>
      'This pass identifies your resident account. It does not mean you have been checked in.';

  @override
  String get qrSignInRequired => 'Please sign in to access your shelter pass.';

  @override
  String get qrInvalid => 'The server returned an invalid shelter pass.';

  @override
  String get quickTitle => 'QUICK UPDATES';

  @override
  String get quickIntro =>
      'Tap once to tell your rescue team what has changed.';

  @override
  String get quickWaterRising => 'Water Rising';

  @override
  String get quickWaterRisingDesc =>
      'The water level is rising at our location.';

  @override
  String get quickInjured => 'Someone Injured';

  @override
  String get quickInjuredDesc =>
      'Someone here is injured and needs medical help.';

  @override
  String get quickNeedMedicine => 'Need Medicine';

  @override
  String get quickNeedMedicineDesc => 'We need medicine.';

  @override
  String get quickMoved => 'We Have Moved';

  @override
  String get quickMovedDesc =>
      'We have moved away from the location in our request.';

  @override
  String get quickSaveFailed => 'The update could not be saved on this device.';

  @override
  String get quickNotAccepted =>
      'The rescue team could not accept this update. Your request may no longer be active.';

  @override
  String quickSendFailedType(String label) {
    return 'Unable to send \"$label\". Please try again.';
  }

  @override
  String get quickSendFailed => 'Unable to send update.';

  @override
  String quickSavedOffline(String label, String time) {
    return '\"$label\" saved at $time. It will send automatically when you are back online.';
  }

  @override
  String quickSent(String label, String time) {
    return '\"$label\" sent to the rescue team at $time.';
  }

  @override
  String quickResultQueued(String label, String time) {
    return '$label: queued at $time';
  }

  @override
  String quickResultSent(String label, String time) {
    return '$label: sent at $time';
  }

  @override
  String get quickOfflineNotice =>
      'You are offline. This update is saved on your phone and will send automatically when you are back online.';

  @override
  String get quickSendBySms => 'Send by SMS now';

  @override
  String get quickSmsUnavailable =>
      'This device could not open an SMS app. Your update stays queued and will send when you are online.';

  @override
  String get guidanceTitle => 'AI SAFETY GUIDANCE';

  @override
  String guidanceSavedOffline(int done, int total) {
    return 'Saved offline • $done/$total completed';
  }

  @override
  String get guidanceSituation => 'Your situation (tap to tailor checklist):';

  @override
  String get shareTitle => 'Share My Location';

  @override
  String get shareGetting => 'Getting your location...';

  @override
  String get shareSubtitle =>
      'Sends a map link of where you are now to family through WhatsApp, SMS or any app.';

  @override
  String get shareOffNote =>
      'Location Sharing is off in Settings. Your location will not be shared.';

  @override
  String get shareOffError =>
      'Location Sharing is off. Turn it on in Settings to share your location link.';

  @override
  String get shareNoLocation =>
      'Your location is not available yet. Turn on GPS and location permission, then try again.';

  @override
  String get shareSheetSubject => 'My location from ResQFlood';

  @override
  String get shareShared => 'Location link shared.';

  @override
  String get shareMenuFailed =>
      'Unable to open the share menu. Please try again.';

  @override
  String get areaTitle => 'Download my area';

  @override
  String get areaWebOnly =>
      'Offline download is only available in the phone app.';

  @override
  String get areaIntro =>
      'Save your area so ResQFlood still helps when there is no internet: the map, shelters, blocked roads, safety tips and the water depth model.';

  @override
  String get areaLocationOffNotice =>
      'Location is off, so the default area (Shah Alam) is selected. Turn on location and tap \"Use my location\".';

  @override
  String get areaDefaultLabel => 'Shah Alam (default)';

  @override
  String areaMyLocationLabel(String lat, String lng) {
    return 'My location ($lat, $lng)';
  }

  @override
  String get areaChoose => 'Choose your area';

  @override
  String get areaChooseNew => 'Download a new area';

  @override
  String get areaFindingLocation => 'Finding your location...';

  @override
  String get areaUseMyLocation => 'Use my location';

  @override
  String get areaHowFar => 'How far around?';

  @override
  String areaEstimate(int maxZoom, int minZoom, String size, int tiles) {
    return 'About $tiles map tiles (zoom $minZoom-$maxZoom), about $size.';
  }

  @override
  String get areaLargeNotice =>
      'This area is large, so the most detailed map zoom is left out to keep the download small.';

  @override
  String get areaDownload => 'Download area';

  @override
  String get areaDownloadReplace => 'Download and replace saved area';

  @override
  String get areaWifiNote =>
      'Use Wi-Fi if you can. Map data © OpenStreetMap contributors.';

  @override
  String areaProgress(int percent, String size) {
    return '$percent% · $size saved';
  }

  @override
  String areaTilesProgress(int done, int total) {
    return 'Map tiles: $done / $total';
  }

  @override
  String get areaCancelDownload => 'Cancel download';

  @override
  String get areaCancelled => 'Download cancelled. Nothing was changed.';

  @override
  String get areaSavedTitle => 'Downloaded area';

  @override
  String areaSavedRadius(int km, String label) {
    return '$label, $km km around';
  }

  @override
  String areaSavedOn(String date) {
    return 'Saved on $date';
  }

  @override
  String get areaRowMap => 'Map';

  @override
  String areaRowMapValue(int maxZoom, int minZoom, int tiles) {
    return '$tiles tiles (zoom $minZoom-$maxZoom)';
  }

  @override
  String areaRowMapMissing(String missing, String value) {
    return '$value, $missing missing';
  }

  @override
  String get areaRowShelters => 'Shelters';

  @override
  String get areaRowBlockedRoads => 'Blocked roads';

  @override
  String get areaRowSafetyTips => 'Safety tips';

  @override
  String get areaRowTopics => 'Emergency topics';

  @override
  String get areaRowDepthModel => 'Depth model';

  @override
  String areaDepthSaved(String size) {
    return 'Saved ($size)';
  }

  @override
  String get areaDepthPlaceholder =>
      'Saved, but it is a placeholder. You will pick the water depth by hand.';

  @override
  String get areaDepthMissing =>
      'Not available. You will pick the water depth by hand.';

  @override
  String get areaShowMap => 'Show offline map';

  @override
  String get areaHideMap => 'Hide offline map';

  @override
  String get areaDelete => 'Delete downloaded area';

  @override
  String get areaDeleteTitle => 'Delete downloaded area?';

  @override
  String get areaDeleteBody =>
      'The saved map, shelter list, blocked roads, safety tips, topics and depth model will be removed from this phone. You can download them again later.';

  @override
  String areaDeleted(String size) {
    return 'Downloaded area deleted. $size freed.';
  }

  @override
  String get areaDeleteFailed => 'Could not delete the area. Try again.';

  @override
  String areaSavedShelters(int count) {
    return 'Saved shelters ($count)';
  }

  @override
  String get areaNoShelters => 'No shelters in this area.';

  @override
  String areaShelterSubtitle(String address, int count, String status) {
    return '$address\n$count free places · $status (when saved)';
  }

  @override
  String areaSavedRoads(int count) {
    return 'Saved blocked roads ($count)';
  }

  @override
  String get areaNoRoads => 'No blocked roads in this area.';

  @override
  String get floodTierClosedAll => 'Closed to All Vehicles';

  @override
  String get floodTierClosedLight => 'Closed to Light Vehicles / 4WD Only';

  @override
  String get floodTierOneLane => 'One Lane Flooded / Caution';

  @override
  String get floodTierPassable => 'Passable / Receded';

  @override
  String get floodCountClosedAll => 'Closed to All';

  @override
  String get floodCountClosedLight => 'Light Vehicles Blocked';

  @override
  String get floodCountOneLane => 'One Lane';

  @override
  String get floodCountReceded => 'Receded';

  @override
  String get floodTypeFlash => 'Flash Flood';

  @override
  String get floodTypeRiver => 'River Overflow';

  @override
  String get floodTypeTidal => 'Tidal Flood';

  @override
  String get floodTypeStanding => 'Standing/Receding Water';

  @override
  String get floodTrendRising => 'Rising';

  @override
  String get floodTrendStable => 'Stable';

  @override
  String get floodTrendReceding => 'Receding';

  @override
  String get floodDepthAnkle => 'Ankle';

  @override
  String get floodDepthKnee => 'Knee';

  @override
  String get floodDepthWaist => 'Waist';

  @override
  String get floodDepthAboveWaist => 'Above waist';

  @override
  String get floodCategoryFederal => 'Federal (FT)';

  @override
  String get floodCategoryState => 'State (J)';

  @override
  String get floodStageActive => 'Active Flood';

  @override
  String get floodStageMonitoring => 'Monitoring';

  @override
  String get floodStageReceding => 'Receding';

  @override
  String get floodStageReopened => 'Reopened';

  @override
  String get floodSourceOfficial => 'Official JKR';

  @override
  String get floodSourceResponder => 'Responder Verified';

  @override
  String get floodSourceResident => 'Resident Pending';

  @override
  String get floodFilterType => 'Flood type';

  @override
  String get floodFilterDistrict => 'District';

  @override
  String get floodFilterTrend => 'Water trend';

  @override
  String get floodFilterCategory => 'Road category';

  @override
  String get floodFilterAll => 'All';

  @override
  String get floodFilterClear => 'Clear filters';

  @override
  String get floodFilterNoMatch => 'No roads match these filters.';

  @override
  String floodWaterDepth(String depth) {
    return 'Water depth: $depth';
  }

  @override
  String floodOfficialDetour(String detour) {
    return 'Official detour: $detour';
  }

  @override
  String floodDetour(String detour) {
    return 'Detour: $detour';
  }

  @override
  String floodOfflineSaved(String time) {
    return 'Offline. Saved $time.';
  }

  @override
  String floodVoteCounts(String still, String receded) {
    return 'Residents: $still still flooded, $receded water receded';
  }

  @override
  String get floodRecheck => 'Waiting for a responder to check again';

  @override
  String get floodVoteStill => 'Still Flooded';

  @override
  String get floodVoteReceded => 'Water Receded';

  @override
  String get floodVoteThanks => 'Thank you. Your answer was counted.';

  @override
  String get floodVoteOffline =>
      'Offline: your answer is saved and will be sent later.';

  @override
  String get floodVoteAlready => 'You already answered for this road update.';

  @override
  String get floodVoteUpdated =>
      'This road was just updated. Check the new status first.';

  @override
  String get floodVoteFailed =>
      'Your answer was not accepted. Sign in as a resident and try again.';

  @override
  String get floodFormPassability => 'Who can still pass? (your estimate)';

  @override
  String get floodFormDepth => 'Water depth';

  @override
  String get floodFormRouteNumber => 'Route number (optional)';

  @override
  String get floodFormKm => 'KM or landmark (optional)';

  @override
  String get floodFormCategory => 'Road category (optional)';

  @override
  String get floodDuplicateTitle => 'Confirm Existing Flood Report';

  @override
  String floodDuplicateBody(String road, String metres) {
    return '$road is already reported about $metres m from you. If it is the same road, confirm that report instead of sending a new one.';
  }

  @override
  String get floodDuplicateUnverified =>
      'A road that is waiting for verification';

  @override
  String get floodDuplicateOther => 'Different road, send my report';

  @override
  String routeCautionRoad(String road, String details) {
    return 'Drive with care on $road: $details';
  }

  @override
  String routeSaferVehicle(String roads) {
    return 'Light vehicles cannot pass $roads. Only a 4WD or other high-clearance vehicle can.';
  }
}
