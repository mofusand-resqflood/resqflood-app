import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'location_service.dart';

/// Why a location link could not be made.
enum ShareLinkIssue {
  /// The resident turned Location Sharing off.
  sharingDisabled,

  /// No current, last known or SOS location is available.
  locationUnavailable,
}

/// Where the shared coordinates came from.
enum ShareLocationSource {
  /// Fresh GPS reading taken when Share was pressed.
  currentGps,

  /// Last known phone location (GPS was off, slow or denied).
  lastKnown,

  /// The location saved with the resident's SOS request.
  sosRequest,
}

/// Result of [ShareLinkService.createShareLink].
class ShareLinkResult {
  const ShareLinkResult._({
    this.mapLink,
    this.message,
    this.source,
    this.capturedAt,
    this.issue,
    this.latitude,
    this.longitude,
  });

  const ShareLinkResult.success({
    required Uri mapLink,
    required String message,
    required ShareLocationSource source,
    DateTime? capturedAt,
    double? latitude,
    double? longitude,
  }) : this._(
         mapLink: mapLink,
         message: message,
         source: source,
         capturedAt: capturedAt,
         latitude: latitude,
         longitude: longitude,
       );

  const ShareLinkResult.failure(ShareLinkIssue issue) : this._(issue: issue);

  final Uri? mapLink;
  final String? message;
  final ShareLocationSource? source;
  final DateTime? capturedAt;
  final ShareLinkIssue? issue;

  /// RQF-339: the coordinates behind [mapLink] (null on failure).
  final double? latitude;
  final double? longitude;

  bool get isSuccess => issue == null && mapLink != null && message != null;
}

/// Creates a location link that a resident can send to family through any
/// app (WhatsApp, Telegram, SMS, email, and so on).
///
/// Link method (RQF-320 decision): a standard Google Maps link
/// (https://www.google.com/maps/search/?api=1&query=LAT,LNG).
/// It opens in any browser or maps app, needs no login, no server and no
/// API key. Each tap on Share takes a fresh GPS reading, so pressing Share
/// again sends the newest location.
class ShareLinkService {
  ShareLinkService({
    LocationService? locationService,
    Future<SharedPreferences> Function()? preferences,
  }) : _locationService = locationService ?? LocationService(),
       _preferences = preferences ?? SharedPreferences.getInstance;

  /// SharedPreferences key for the resident "Location Sharing" setting.
  ///
  /// The settings screen (settings_service.dart, another story) must write
  /// this same key: true = sharing allowed, false = sharing blocked.
  static const String locationSharingKey =
      'resident_location_sharing_enabled';

  /// Used when the resident has never changed the setting.
  static const bool defaultLocationSharingEnabled = true;

  /// RQF-339: at or below this battery level during an active SOS, the
  /// low-battery last-known GPS alert is sent to the emergency contacts.
  static const int lowBatteryThresholdPercent = 10;

  static bool isLowBattery(int batteryPercent) =>
      batteryPercent <= lowBatteryThresholdPercent;

  static const String _mapBaseUrl = 'https://www.google.com/maps/search/';

  final LocationService _locationService;
  final Future<SharedPreferences> Function() _preferences;

  /// Reads the Location Sharing setting.
  ///
  /// If the setting cannot be read, sharing is treated as OFF so that
  /// location is never shared by mistake.
  Future<bool> isLocationSharingEnabled() async {
    try {
      final preferences = await _preferences();
      return preferences.getBool(locationSharingKey) ??
          defaultLocationSharingEnabled;
    } catch (_) {
      return false;
    }
  }

  /// True when both values are real latitude/longitude numbers.
  static bool isValidCoordinate(double? latitude, double? longitude) {
    return latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180 &&
        !(latitude == 0 && longitude == 0);
  }

  /// Builds the map link. Coordinates are rounded to 6 decimals
  /// (about 0.1 m), which is enough for rescue and keeps the link short.
  static Uri buildMapLink(double latitude, double longitude) {
    if (!isValidCoordinate(latitude, longitude)) {
      throw ArgumentError('Invalid coordinates: $latitude, $longitude');
    }

    final lat = latitude.toStringAsFixed(6);
    final lng = longitude.toStringAsFixed(6);

    return Uri.parse('$_mapBaseUrl?api=1&query=$lat,$lng');
  }

  /// Builds the text sent to family. Only the location, time and
  /// rescue status are included (no phone number, name or request ID).
  static String buildShareMessage({
    required Uri mapLink,
    required ShareLocationSource source,
    DateTime? capturedAt,
    double? accuracyMeters,
    String? requestStatusLabel,
  }) {
    final lines = <String>[
      'ResQFlood: this is my location.',
      '',
      switch (source) {
        ShareLocationSource.currentGps => 'My current location:',
        ShareLocationSource.lastKnown => 'My last known location:',
        ShareLocationSource.sosRequest =>
          'My location when I sent my SOS request:',
      },
      mapLink.toString(),
    ];

    if (capturedAt != null) {
      lines.add('Location time: ${formatTime(capturedAt)}');
    }

    if (accuracyMeters != null &&
        accuracyMeters.isFinite &&
        accuracyMeters > 0) {
      lines.add('Accuracy: about ${accuracyMeters.round()} m');
    }

    if (requestStatusLabel != null && requestStatusLabel.trim().isNotEmpty) {
      lines.add('Rescue request status: ${requestStatusLabel.trim()}');
    }

    lines
      ..add('')
      ..add(
        'This link shows where I was at the time above. '
        'I will share again if I move.',
      )
      ..add('Sent from the ResQFlood app.');

    return lines.join('\n');
  }

  /// RQF-339: "GPS: 3.139003,101.686855" line, or "GPS: Unavailable".
  static String _gpsLine(double? latitude, double? longitude) {
    if (!isValidCoordinate(latitude, longitude)) return 'GPS: Unavailable';
    return 'GPS: ${latitude!.toStringAsFixed(6)},'
        '${longitude!.toStringAsFixed(6)}';
  }

  static String _sourceLine(ShareLocationSource source) => switch (source) {
    ShareLocationSource.currentGps => 'My current location:',
    ShareLocationSource.lastKnown => 'My last known location:',
    ShareLocationSource.sosRequest => 'My location when I sent my SOS request:',
  };

  /// RQF-339: message for the batch "Send Safe Check-In" action.
  /// Contains my status (safe), the coordinates, the map link and the time.
  /// No phone number, name or request ID is included.
  static String buildSafeCheckInMessage({
    required Uri mapLink,
    required ShareLocationSource source,
    double? latitude,
    double? longitude,
    DateTime? capturedAt,
    double? accuracyMeters,
  }) {
    final lines = <String>[
      'ResQFlood SAFE CHECK-IN',
      'Status: I am safe.',
      '',
      _sourceLine(source),
      _gpsLine(latitude, longitude),
      mapLink.toString(),
    ];

    if (capturedAt != null) {
      lines.add('Location time: ${formatTime(capturedAt)}');
    }

    if (accuracyMeters != null &&
        accuracyMeters.isFinite &&
        accuracyMeters > 0) {
      lines.add('Accuracy: about ${accuracyMeters.round()} m');
    }

    lines
      ..add('')
      ..add('Sent from the ResQFlood app.');

    return lines.join('\n');
  }

  /// RQF-339: message for the low-battery last-known GPS alert.
  static String buildLowBatteryAlertMessage({
    required int batteryPercent,
    required Uri mapLink,
    required ShareLocationSource source,
    double? latitude,
    double? longitude,
    DateTime? capturedAt,
  }) {
    final lines = <String>[
      'ResQFlood LOW BATTERY ALERT',
      'My phone battery is at $batteryPercent% and I have an active '
          'rescue request. My phone may switch off soon.',
      '',
      _sourceLine(source),
      _gpsLine(latitude, longitude),
      mapLink.toString(),
    ];

    if (capturedAt != null) {
      lines.add('Location time: ${formatTime(capturedAt)}');
    }

    lines
      ..add('')
      ..add('Sent from the ResQFlood app.');

    return lines.join('\n');
  }

  /// RQF-339: the sms: link for a batch of [phoneNumbers].
  /// Returns `null` when there is no usable number.
  static Uri? buildBatchSmsUri({
    required List<String> phoneNumbers,
    required String message,
  }) {
    final recipients = phoneNumbers
        .map((p) => p.replaceAll(RegExp(r'[^0-9+]'), ''))
        .where((p) => p.isNotEmpty)
        .join(',');
    if (recipients.isEmpty) return null;

    // Explicit encoding avoids converting spaces to "+" in non-HTTP URIs.
    return Uri.parse('sms:$recipients?body=${Uri.encodeComponent(message)}');
  }

  /// RQF-339: opens the SMS app addressed to all [phoneNumbers] with the
  /// message filled in. The app never sends an SMS by itself: the resident
  /// presses Send. Returns `true` when the SMS app opened.
  static Future<bool> launchBatchSms({
    required List<String> phoneNumbers,
    required String message,
    Future<bool> Function(Uri uri)? launcher,
  }) async {
    final uri = buildBatchSmsUri(phoneNumbers: phoneNumbers, message: message);
    if (uri == null) return false;

    try {
      return await (launcher ??
          (u) => launchUrl(u, mode: LaunchMode.externalApplication))(uri);
    } catch (_) {
      return false;
    }
  }

  /// Formats a time in the phone's local time zone, for example
  /// "10 Dec 2026, 8:05 AM (UTC+08:00)".
  static String formatTime(DateTime time) {
    final local = time.toLocal();
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');

    return '${DateFormat('d MMM yyyy, h:mm a').format(local)} '
        '(UTC$sign$hours:$minutes)';
  }

  /// Checks the Location Sharing setting, gets the best location and
  /// returns the link plus the message to share.
  ///
  /// Order of location sources:
  /// 1. fresh GPS reading,
  /// 2. last known phone location,
  /// 3. the SOS request location ([fallbackLatitude]/[fallbackLongitude]).
  Future<ShareLinkResult> createShareLink({
    double? fallbackLatitude,
    double? fallbackLongitude,
    DateTime? fallbackCapturedAt,
    String? requestStatusLabel,
  }) async {
    // Respect the Location Sharing setting before touching GPS.
    if (!await isLocationSharingEnabled()) {
      return const ShareLinkResult.failure(ShareLinkIssue.sharingDisabled);
    }

    LocationResult? result;

    try {
      result = await _locationService.getCurrentLocation();
    } catch (_) {
      result = null;
    }

    final location = result?.location;

    if (location != null &&
        isValidCoordinate(location.latitude, location.longitude)) {
      final source = location.isLastKnown
          ? ShareLocationSource.lastKnown
          : ShareLocationSource.currentGps;
      final mapLink = buildMapLink(location.latitude, location.longitude);

      return ShareLinkResult.success(
        mapLink: mapLink,
        source: source,
        capturedAt: location.capturedAt,
        latitude: location.latitude,
        longitude: location.longitude,
        message: buildShareMessage(
          mapLink: mapLink,
          source: source,
          capturedAt: location.capturedAt,
          accuracyMeters: location.accuracyMeters,
          requestStatusLabel: requestStatusLabel,
        ),
      );
    }

    if (isValidCoordinate(fallbackLatitude, fallbackLongitude)) {
      final mapLink = buildMapLink(fallbackLatitude!, fallbackLongitude!);

      return ShareLinkResult.success(
        mapLink: mapLink,
        source: ShareLocationSource.sosRequest,
        capturedAt: fallbackCapturedAt,
        latitude: fallbackLatitude,
        longitude: fallbackLongitude,
        message: buildShareMessage(
          mapLink: mapLink,
          source: ShareLocationSource.sosRequest,
          capturedAt: fallbackCapturedAt,
          requestStatusLabel: requestStatusLabel,
        ),
      );
    }

    return const ShareLinkResult.failure(
      ShareLinkIssue.locationUnavailable,
    );
  }
}
