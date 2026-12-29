import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/submit_guard.dart';
import '../models/offline_item.dart';
import '../models/sos_request.dart';
import 'offline_queue_service.dart';
import 'sync_service.dart';

typedef SosCurrentUserId = String? Function();

typedef SosQueueAdd = Future<int> Function({
  required String requestType,
  required String payload,
  String? clientId,
});

typedef SosQueueRead = Future<List<OfflineItem>> Function();
typedef SosSyncPending = Future<void> Function();

/// RQF-309: victim categories the SOS form can send, in storage order.
const List<String> sosVictimCategories = [
  'elderly',
  'child',
  'disabled',
  'pregnant',
  'pets',
];

String newSosCaseId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));

  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  final hex = bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();

  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20)}';
}

class PreparedSos {
  PreparedSos({
    required this.id,
    required this.actorId,
    required this.request,
    required this.payload,
    this.latitude,
    this.longitude,
    Uint8List? photo,
  }) : photo = photo == null ? null : Uint8List.fromList(photo);

  final String id;
  final String actorId;
  final SosRequest request;
  final Map<String, dynamic> payload;
  final double? latitude;
  final double? longitude;
  final Uint8List? photo;

  int? localQueueId;
  bool serverConfirmed = false;

  Map<String, dynamic> toQueueJson() {
    return {
      'version': 2,
      'case_id': id,
      'actor_id': actorId,
      'payload': payload,
      'photo_base64': photo == null ? null : base64Encode(photo!),
    };
  }
}

class SosSubmissionResult {
  const SosSubmissionResult({required this.id, required this.isQueued});

  /// The same case UUID is retained for online and offline retries.
  final String id;
  final bool isQueued;
}

class SosService {
  SosService._()
    : _currentUserId = _defaultCurrentUserId,
      _addToQueue = _defaultAddToQueue,
      _getAllItems = _defaultGetAllItems,
      _syncPendingItems = _defaultSyncPendingItems;

  SosService.forTesting({
    required this._currentUserId,
    required this._addToQueue,
    required this._getAllItems,
    required this._syncPendingItems,
  });

  static final SosService instance = SosService._();

  static String? _defaultCurrentUserId() =>
      Supabase.instance.client.auth.currentUser?.id;

  static Future<int> _defaultAddToQueue({
    required String requestType,
    required String payload,
    String? clientId,
  }) {
    return OfflineQueueService.instance.addToQueue(
      requestType: requestType,
      payload: payload,
      clientId: clientId,
    );
  }

  static Future<List<OfflineItem>> _defaultGetAllItems() =>
      OfflineQueueService.instance.getAllItems();

  static Future<void> _defaultSyncPendingItems() =>
      SyncService.instance.syncPendingItems();

  final SosCurrentUserId _currentUserId;
  final SosQueueAdd _addToQueue;
  final SosQueueRead _getAllItems;
  final SosSyncPending _syncPendingItems;

  /// RQF-450: a second tap on the same case joins the first one.
  final SubmitGuard _guard = SubmitGuard();

  PreparedSos prepare(
    SosRequest request, {
    double? latitude,
    double? longitude,
    Uint8List? jpegPhoto,
  }) {
    final actor = _currentUserId();

    if (actor == null) {
      throw StateError('Sign in before preparing a rescue request.');
    }

    if (request.peopleAffected < 1 || request.peopleAffected > 10000) {
      throw ArgumentError('People count must be between 1 and 10,000.');
    }

    final emergencyType = request.emergencyType.trim();

    if (emergencyType.isEmpty || emergencyType.length > 160) {
      throw ArgumentError('Enter a valid emergency type.');
    }

    final victimCategories = _cleanVictimCategories(request.victimCategories);

    if ((latitude == null) != (longitude == null)) {
      throw ArgumentError('Both GPS coordinates are required.');
    }

    if (latitude != null &&
        (!latitude.isFinite ||
            !longitude!.isFinite ||
            latitude < -90 ||
            latitude > 90 ||
            longitude < -180 ||
            longitude > 180)) {
      throw ArgumentError('Invalid GPS coordinates.');
    }

    if (jpegPhoto != null &&
        (jpegPhoto.isEmpty || jpegPhoto.length > 5242880)) {
      throw ArgumentError('The compressed photo must be below 5 MB.');
    }

    final id = newSosCaseId();

    final description = [
      'Reported location: ${request.location.trim()}',
      'Medical emergency: ${request.medicalEmergency ? 'Yes' : 'No'}',
      if (request.waterDepth != null && request.waterDepth!.trim().isNotEmpty)
        'Estimated water depth: ${request.waterDepth!.trim()}',
      if (request.description.trim().isNotEmpty) request.description.trim(),
    ].join('\n\n');

    if (description.length > 12000) {
      throw ArgumentError('The request description is too long.');
    }

    return PreparedSos(
      id: id,
      actorId: actor,
      request: request,
      latitude: latitude,
      longitude: longitude,
      photo: jpegPhoto,
      payload: Map<String, dynamic>.unmodifiable({
        'help_type': emergencyType,
        'description': description,
        'people_count': request.peopleAffected,
        'victim_categories': victimCategories,
        'latitude': latitude,
        'longitude': longitude,
        'photo_path': jpegPhoto == null ? null : '$actor/$id/photo.jpg',
      }),
    );
  }

  /// RQF-309: only the five known categories are accepted. The list is
  /// stored in a fixed order so a retry sends exactly the same payload.
  static List<String> _cleanVictimCategories(List<String> values) {
    final wanted = <String>{};

    for (final value in values) {
      final key = value.trim().toLowerCase();

      if (!sosVictimCategories.contains(key)) {
        throw ArgumentError('Unknown victim category: $value');
      }

      wanted.add(key);
    }

    return List<String>.unmodifiable([
      for (final key in sosVictimCategories)
        if (wanted.contains(key)) key,
    ]);
  }

  Future<OfflineItem?> _ensureQueued(PreparedSos prepared) async {
    if (_currentUserId() != prepared.actorId) {
      throw StateError('Sign in with the account that prepared this request.');
    }

    final encodedPayload = jsonEncode(prepared.toQueueJson());

    if (prepared.localQueueId != null) {
      List<OfflineItem>? items;

      try {
        items = await _getAllItems();
      } catch (_) {
        // A database read failure does not prove the original write failed.
      }

      if (items != null) {
        for (final item in items) {
          if (item.id == prepared.localQueueId) {
            if (item.clientId != prepared.id ||
                item.requestType != 'sos' ||
                item.payload != encodedPayload) {
              throw StateError(
                'The saved SOS queue item does not match this case.',
              );
            }

            return item;
          }
        }
      }
    }

    final insertedId = await _addToQueue(
      requestType: 'sos',
      payload: encodedPayload,
      clientId: prepared.id,
    );

    if (insertedId > 0) {
      prepared.localQueueId = insertedId;

      try {
        final items = await _getAllItems();

        for (final item in items) {
          if (item.id == insertedId) return item;
        }
      } catch (_) {
        // The queue write succeeded. A failed read must not undo that fact.
      }

      return null;
    }

    // A zero ID means the database rejected a duplicate client ID.
    final items = await _getAllItems();

    OfflineItem? existing;

    for (final item in items) {
      if (item.clientId == prepared.id) {
        existing = item;
        break;
      }
    }

    if (existing == null) {
      throw StateError(
        'The SOS queue did not confirm a saved item for this case ID.',
      );
    }

    if (existing.requestType != 'sos' || existing.payload != encodedPayload) {
      throw StateError(
        'This case ID already exists with different request contents.',
      );
    }

    prepared.localQueueId = existing.id;
    return existing;
  }

  Future<OfflineItem?> _readQueuedItem(PreparedSos prepared) async {
    try {
      final items = await _getAllItems();

      for (final item in items) {
        if (item.clientId == prepared.id) return item;
      }
    } catch (_) {
      // The queue state cannot be confirmed by a failed UI read.
    }

    return null;
  }

  /// RQF-450: the case ID is the idempotency key. The queue and the server
  /// both refuse a second row with the same case ID, so a retry is safe.
  Future<SosSubmissionResult> submit(
    PreparedSos prepared, {
    bool queueOnly = false,
  }) => _guard.run(
    '${prepared.id}:$queueOnly',
    () => _submitOnce(prepared, queueOnly: queueOnly),
  );

  Future<SosSubmissionResult> _submitOnce(
    PreparedSos prepared, {
    required bool queueOnly,
  }) async {
    if (prepared.serverConfirmed) {
      return SosSubmissionResult(id: prepared.id, isQueued: false);
    }

    final existing = await _ensureQueued(prepared);

    if (existing?.status == OfflineItemStatus.synced) {
      prepared.serverConfirmed = true;

      return SosSubmissionResult(id: prepared.id, isQueued: false);
    }

    if (queueOnly) {
      return SosSubmissionResult(id: prepared.id, isQueued: true);
    }

    // This invokes the existing FIFO worker. It does not transmit SOS
    // directly or bypass older pending queue entries.
    await _syncPendingItems();

    final latest = await _readQueuedItem(prepared);

    if (latest?.status == OfflineItemStatus.synced) {
      prepared.serverConfirmed = true;

      return SosSubmissionResult(id: prepared.id, isQueued: false);
    }

    // Pending, syncing, failed, or an unreadable queue status must not
    // be represented as a confirmed server receipt.
    return SosSubmissionResult(id: prepared.id, isQueued: true);
  }

  /// Closes the resident's active request and releases its assignment.
  ///
  /// Returns a one-time-use shelter pass token when [arrivedAtPps] is true.
  /// [rpc] is only for tests; the app uses the Supabase client.
  Future<String?> closeActiveRequest({
    required String requestId,
    required bool arrivedAtPps,
    Future<dynamic> Function(String function, Map<String, dynamic> params)? rpc,
  }) async {
    final actor = _currentUserId();

    if (actor == null) {
      throw StateError('Sign in before closing your rescue request.');
    }

    if (requestId.trim().isEmpty) {
      throw ArgumentError('A valid request ID is required.');
    }

    final params = <String, dynamic>{
      'p_request_id': requestId,
      'p_destination': arrivedAtPps ? 'pps' : 'home',
    };

    final dynamic response = rpc != null
        ? await rpc('resident_close_request', params)
        : await Supabase.instance.client.rpc(
            'resident_close_request',
            params: params,
          );

    if (response is! Map) {
      throw StateError('The server returned an invalid closure response.');
    }

    final expectedStatus = arrivedAtPps ? 'closed' : 'cancelled';

    if (response['status'] != expectedStatus) {
      throw StateError('The server did not confirm the request closure.');
    }

    if (!arrivedAtPps) {
      return null;
    }

    final token = response['pass_token']?.toString();

    if (token == null || token.isEmpty) {
      throw StateError('The shelter pass could not be created.');
    }

    return token;
  }

  /// Compatibility for existing callers.
  ///
  /// New UI should retain a PreparedSos and reuse it for retries.
  Future<SosSubmissionResult> submitRequest(SosRequest request) {
    return submit(prepare(request));
  }
}
