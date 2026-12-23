// ResQFlood | Resident | Profile
//
// RQF-339: batch safe check-in and low-battery last-known GPS alert for the
// resident's emergency contacts.
//
// How a message reaches the contacts: the app opens the phone's SMS app with
// all chosen numbers and the message filled in (the same rule as RQF-331:
// the app never sends an SMS by itself, the resident presses Send).
//
// Offline: the message is saved in the local SQLite queue (request type
// `emergency_alert`). When the phone is online again, SyncService opens the
// SMS app with the saved message.
import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/emergency_contact.dart';
import 'connectivity_service.dart';
import 'offline_queue_service.dart';
import 'share_link_service.dart';
import 'tracking_request_cache.dart';

/// Saves an alert in the offline queue. Replaced in tests.
typedef QueueEmergencyAlert = Future<int> Function({
  required EmergencyAlertKind kind,
  required List<String> recipientPhones,
  required String message,
  double? latitude,
  double? longitude,
  int? batteryPercent,
});

Future<int> _queueInSqlite({
  required EmergencyAlertKind kind,
  required List<String> recipientPhones,
  required String message,
  double? latitude,
  double? longitude,
  int? batteryPercent,
}) {
  return OfflineQueueService.instance.queueEmergencyAlert(
    kind: kind,
    recipientPhones: recipientPhones,
    message: message,
    latitude: latitude,
    longitude: longitude,
    batteryPercent: batteryPercent,
  );
}

/// What happened when the resident pressed Send Safe Check-In.
enum SafeCheckInOutcome {
  /// The SMS app opened with the message for all chosen contacts.
  opened,

  /// Offline: saved in the SQLite queue, sent when the phone is online.
  queued,

  /// Online, but the SMS app could not open: saved in the queue instead.
  queuedSmsUnavailable,

  /// The resident turned Location Sharing off in Settings.
  sharingOff,

  /// No GPS, last known or SOS location is available.
  noLocation,

  /// No contact was chosen.
  noContacts,
}

class SafeCheckInResult {
  const SafeCheckInResult(this.outcome, {this.count = 0});

  final SafeCheckInOutcome outcome;

  /// Number of contacts the check-in is for.
  final int count;
}

class EmergencyAlertService {
  EmergencyAlertService({
    ShareLinkService? shareLinkService,
    Future<bool> Function()? isOnline,
    Future<bool> Function(Uri uri)? smsLauncher,
    QueueEmergencyAlert? queueAlert,
  }) : _shareLinkService = shareLinkService ?? ShareLinkService(),
       _isOnline = isOnline ?? ConnectivityService().checkConnection,
       _smsLauncher = smsLauncher,
       _queueAlert = queueAlert ?? _queueInSqlite;

  final ShareLinkService _shareLinkService;
  final Future<bool> Function() _isOnline;
  final Future<bool> Function(Uri uri)? _smsLauncher;
  final QueueEmergencyAlert _queueAlert;

  /// Sends my current status (safe) and coordinates to [contacts].
  Future<SafeCheckInResult> sendSafeCheckIn(
    List<EmergencyContact> contacts,
  ) async {
    if (contacts.isEmpty) {
      return const SafeCheckInResult(SafeCheckInOutcome.noContacts);
    }

    final link = await _shareLinkService.createShareLink();
    if (!link.isSuccess) {
      return SafeCheckInResult(
        link.issue == ShareLinkIssue.sharingDisabled
            ? SafeCheckInOutcome.sharingOff
            : SafeCheckInOutcome.noLocation,
      );
    }

    final message = ShareLinkService.buildSafeCheckInMessage(
      mapLink: link.mapLink!,
      source: link.source ?? ShareLocationSource.lastKnown,
      latitude: link.latitude,
      longitude: link.longitude,
      capturedAt: link.capturedAt,
    );
    final phones = contacts.map((c) => c.phone).toList();

    Future<SafeCheckInResult> queue(SafeCheckInOutcome outcome) async {
      await _queueAlert(
        kind: EmergencyAlertKind.safeCheckIn,
        recipientPhones: phones,
        message: message,
        latitude: link.latitude,
        longitude: link.longitude,
      );
      return SafeCheckInResult(outcome, count: contacts.length);
    }

    bool online;
    try {
      online = await _isOnline();
    } catch (_) {
      online = false;
    }
    if (!online) return queue(SafeCheckInOutcome.queued);

    final opened = await ShareLinkService.launchBatchSms(
      phoneNumbers: phones,
      message: message,
      launcher: _smsLauncher,
    );
    if (opened) {
      return SafeCheckInResult(
        SafeCheckInOutcome.opened,
        count: contacts.length,
      );
    }
    return queue(SafeCheckInOutcome.queuedSmsUnavailable);
  }
}

/// What one battery check decided.
enum LowBatteryOutcome {
  /// The alert was saved in the queue (it is delivered by SyncService).
  queued,

  /// No active SOS request, so there is nothing to alert about.
  noActiveSos,

  /// The battery is above the limit or could not be read.
  batteryOk,

  /// The alert for this SOS request was already queued.
  alreadyQueued,

  /// The resident has no saved emergency contacts.
  noContacts,

  /// Location Sharing is off, or no location is available.
  noLocation,
}

/// RQF-339: while an SOS request is active, checks the battery level and
/// queues a last-known GPS alert for all emergency contacts when it drops to
/// 10% or lower. It is queued only once for each SOS request.
class LowBatteryAlertService {
  LowBatteryAlertService({
    Future<int?> Function()? readBattery,
    String? Function()? currentUserId,
    TrackingRequestCacheStore? trackingCache,
    required Future<List<EmergencyContact>?> Function(String userId)
    readContacts,
    ShareLinkService? shareLinkService,
    QueueEmergencyAlert? queueAlert,
    Future<SharedPreferences> Function()? preferences,
    this.interval = const Duration(minutes: 1),
  }) : _readBattery = readBattery ?? _readDeviceBattery,
       _currentUserId = currentUserId ?? _supabaseUserId,
       _trackingCache = trackingCache ?? TrackingRequestCache(),
       _readContacts = readContacts,
       _shareLinkService = shareLinkService ?? ShareLinkService(),
       _queueAlert = queueAlert ?? _queueInSqlite,
       _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<int?> Function() _readBattery;
  final String? Function() _currentUserId;
  final TrackingRequestCacheStore _trackingCache;
  final Future<List<EmergencyContact>?> Function(String userId) _readContacts;
  final ShareLinkService _shareLinkService;
  final QueueEmergencyAlert _queueAlert;
  final Future<SharedPreferences> Function() _preferences;

  /// How often the battery is checked while the app is open.
  final Duration interval;

  Timer? _timer;
  bool _checking = false;

  /// Remembers which SOS request already has its low-battery alert.
  static String sentKey(String userId) =>
      'rqf339.low_battery_alert_sos.v1.$userId';

  static String? _supabaseUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static Future<int?> _readDeviceBattery() async {
    try {
      return await Battery().batteryLevel;
    } catch (_) {
      // Not supported (for example in some browsers).
      return null;
    }
  }

  /// Starts checking now and then every [interval].
  void start() {
    stop();
    unawaited(_safeCheck());
    _timer = Timer.periodic(interval, (_) => unawaited(_safeCheck()));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _safeCheck() async {
    try {
      await checkOnce();
    } catch (error) {
      debugPrint('RQF-339 low battery check failed: $error');
    }
  }

  /// One check. Safe to call at any time.
  Future<LowBatteryOutcome> checkOnce() async {
    if (_checking) return LowBatteryOutcome.alreadyQueued;
    _checking = true;
    try {
      final userId = _currentUserId();
      if (userId == null || userId.isEmpty) {
        return LowBatteryOutcome.noActiveSos;
      }

      final sos = await _trackingCache.read(userId);
      if (sos == null || !sos.isActive) return LowBatteryOutcome.noActiveSos;

      final level = await _readBattery();
      if (level == null || !ShareLinkService.isLowBattery(level)) {
        return LowBatteryOutcome.batteryOk;
      }

      final prefs = await _preferences();
      if (prefs.getString(sentKey(userId)) == sos.id) {
        return LowBatteryOutcome.alreadyQueued;
      }

      final contacts = await _readContacts(userId) ?? const [];
      if (contacts.isEmpty) return LowBatteryOutcome.noContacts;

      final link = await _shareLinkService.createShareLink(
        fallbackLatitude: sos.latitude,
        fallbackLongitude: sos.longitude,
        fallbackCapturedAt: sos.createdAt,
      );
      if (!link.isSuccess) return LowBatteryOutcome.noLocation;

      final message = ShareLinkService.buildLowBatteryAlertMessage(
        batteryPercent: level,
        mapLink: link.mapLink!,
        source: link.source ?? ShareLocationSource.lastKnown,
        latitude: link.latitude,
        longitude: link.longitude,
        capturedAt: link.capturedAt,
      );

      await _queueAlert(
        kind: EmergencyAlertKind.lowBattery,
        recipientPhones: contacts.map((c) => c.phone).toList(),
        message: message,
        latitude: link.latitude,
        longitude: link.longitude,
        batteryPercent: level,
      );
      await prefs.setString(sentKey(userId), sos.id!);
      return LowBatteryOutcome.queued;
    } finally {
      _checking = false;
    }
  }
}
