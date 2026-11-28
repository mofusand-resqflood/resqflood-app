import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sos_request.dart';
import 'connectivity_service.dart';
import 'local_database.dart';
import 'offline_queue_service.dart';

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

  /// Always the same case UUID, online and offline.
  final String id;
  final bool isQueued;
}

class SosService {
  SosService._();

  static final SosService instance = SosService._();

  final _database = LocalDatabase.instance;
  final _queue = OfflineQueueService.instance;
  final _connectivity = ConnectivityService();

  SupabaseClient get _client => Supabase.instance.client;

  PreparedSos prepare(
    SosRequest request, {
    double? latitude,
    double? longitude,
    Uint8List? jpegPhoto,
  }) {
    final actor = _client.auth.currentUser?.id;

    if (actor == null) {
      throw StateError('Sign in before preparing a rescue request.');
    }

    if (request.peopleAffected < 1 || request.peopleAffected > 10000) {
      throw ArgumentError('People count must be between 1 and 10,000.');
    }

    if (request.emergencyType.trim().isEmpty ||
        request.emergencyType.trim().length > 160) {
      throw ArgumentError('Enter a valid emergency type.');
    }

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
        'help_type': request.emergencyType.trim(),
        'description': description,
        'people_count': request.peopleAffected,
        'latitude': latitude,
        'longitude': longitude,
        'photo_path': jpegPhoto == null ? null : '$actor/$id/photo.jpg',
      }),
    );
  }

  Future<void> _ensureQueued(PreparedSos prepared) async {
    if (_client.auth.currentUser?.id != prepared.actorId) {
      throw StateError('Sign in with the account that prepared this request.');
    }

    if (prepared.localQueueId != null) return;

    prepared.localQueueId = await _queue.addToQueue(
      requestType: 'sos_v2',
      payload: jsonEncode(prepared.toQueueJson()),
    );
  }

  Future<SosSubmissionResult> submit(
    PreparedSos prepared, {
    bool queueOnly = false,
  }) async {
    if (prepared.serverConfirmed) {
      return SosSubmissionResult(id: prepared.id, isQueued: false);
    }

    // If local persistence fails, let the caller report it honestly.
    await _ensureQueued(prepared);

    if (queueOnly) {
      return SosSubmissionResult(id: prepared.id, isQueued: true);
    }

    try {
      if (!await _connectivity.checkConnection()) {
        return SosSubmissionResult(id: prepared.id, isQueued: true);
      }

      await transmit(prepared.toQueueJson());

      prepared.serverConfirmed = true;

      try {
        await _database.removeQueued(prepared.localQueueId!);
      } catch (_) {
        // A later replay is safe because the server receipt is idempotent.
      }

      await _refreshBadge();

      return SosSubmissionResult(id: prepared.id, isQueued: false);
    } catch (_) {
      // The persisted item remains available for replay.
      //
      // This does not mean the server definitely did not receive it:
      // a response can be lost after commit.
      return SosSubmissionResult(id: prepared.id, isQueued: true);
    }
  }

  /// Compatibility for existing callers.
  ///
  /// New UI should retain a PreparedSos and call submit() so retries reuse
  /// the same case ID.
  Future<SosSubmissionResult> submitRequest(SosRequest request) {
    return submit(prepare(request));
  }

  /// Replays a durable, account-owned payload.
  Future<void> transmit(Map<String, dynamic> envelope) async {
    final actor = envelope['actor_id'] as String;
    final id = envelope['case_id'] as String;

    void checkActor() {
      if (_client.auth.currentUser?.id != actor) {
        throw StateError('The original signed-in account is required.');
      }
    }

    checkActor();

    final payload = Map<String, dynamic>.from(envelope['payload'] as Map);

    final encodedPhoto = envelope['photo_base64'] as String?;

    if (encodedPhoto != null) {
      final bytes = base64Decode(encodedPhoto);
      final path = '$actor/$id/photo.jpg';
      final bucket = _client.storage.from('incident-photos');

      if (bytes.isEmpty || bytes.length > 5242880) {
        throw StateError('Invalid queued photo.');
      }

      try {
        await bucket.uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
      } on StorageException {
        // Only an actual duplicate-object conflict is accepted as a retry.
        // Other failures remain queued.
        checkActor();

        // Downloading also checks that the immutable retry object matches.
        // Never treat an unrelated upload error as proof of success.
        final existing = await bucket.download(path);

        if (!_sameBytes(existing, bytes)) {
          throw StateError('Stored photo differs from this case.');
        }
      }
    }

    checkActor();

    final result = await _client.rpc(
      'submit_resident_sos',
      params: {
        'p_id': id,
        'p_expected_resident_id': actor,
        'p_payload': payload,
      },
    );

    if (result is! Map ||
        result['id'] != id ||
        !['applied', 'already_applied'].contains(result['result'])) {
      throw StateError('The server did not return a valid case receipt.');
    }
  }

  bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;

    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }

    return true;
  }

  Future<void> _refreshBadge() async {
    try {
      await _queue.refreshQueueCount();
    } catch (_) {
      // Badge refresh is not a submission receipt.
    }
  }
}
