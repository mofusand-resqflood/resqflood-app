import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_database.dart';
import 'offline_queue_service.dart';

/// Performs the server-side part of a v2 SOS submission.
///
/// Calls for the same case UUID share one in-flight operation. The durable
/// queue and SyncService remain responsible for ordering and retries.
class SosSubmissionTransport {
  SosSubmissionTransport._();

  static final SosSubmissionTransport instance = SosSubmissionTransport._();

  final Map<String, Future<void>> _inFlight = {};

  Future<void> transmit(Map<String, dynamic> envelope) async {
    final caseId = envelope['case_id'];
    if (caseId is! String || caseId.isEmpty) {
      throw StateError('Queued SOS has no valid case ID.');
    }

    final existing = _inFlight[caseId];
    if (existing != null) {
      return existing;
    }

    final operation = _transmitOnce(envelope);
    _inFlight[caseId] = operation;

    try {
      await operation;
    } finally {
      if (identical(_inFlight[caseId], operation)) {
        _inFlight.remove(caseId);
      }
    }
  }

  Future<void> _transmitOnce(Map<String, dynamic> envelope) async {
    if (envelope['version'] != 2) {
      throw StateError('Unsupported SOS payload version.');
    }

    final actor = envelope['actor_id'];
    final caseId = envelope['case_id'];

    if (actor is! String ||
        actor.isEmpty ||
        caseId is! String ||
        caseId.isEmpty) {
      throw StateError('Queued SOS identity is invalid.');
    }

    final client = Supabase.instance.client;

    void checkActor() {
      if (client.auth.currentUser?.id != actor) {
        throw StateError(
          'Sign in with the original account to sync this SOS request.',
        );
      }
    }

    checkActor();

    final rawPayload = envelope['payload'];
    if (rawPayload is! Map) {
      throw StateError('Queued SOS payload is invalid.');
    }

    final payload = Map<String, dynamic>.from(rawPayload);
    final encodedPhoto = envelope['photo_base64'];

    if (encodedPhoto != null && encodedPhoto is! String) {
      throw StateError('Queued SOS photo data is invalid.');
    }

    if (encodedPhoto == null && payload['photo_path'] != null) {
      throw StateError('SOS photo path exists but photo data is missing.');
    }

    // The SOS goes first, without the photo, so a weak signal cannot hold
    // back the rescue request.
    final photo = <String, dynamic>{
      'actor_id': actor,
      'case_id': caseId,
      'photo_base64': encodedPhoto,
      'photo_path': payload['photo_path'],
    };

    try {
      await _submit(caseId, actor, {...payload, 'photo_path': null});
    } on PostgrestException catch (error) {
      // An older app version already sent this case with the photo path.
      if (encodedPhoto == null || !error.message.contains('Case ID reused')) {
        rethrow;
      }
      await uploadPhoto(photo);
      checkActor();
      await _submit(caseId, actor, payload);
      return;
    }

    if (encodedPhoto != null) {
      // Saved as its own item: it is retried until the photo arrives.
      await OfflineQueueService.instance.addToQueue(
        requestType: LocalDatabase.requestTypeSosPhoto,
        payload: jsonEncode({...photo, '_rqf_owner_id': actor}),
        clientId: '$caseId-photo',
      );
    }
  }

  Future<void> _submit(
    String caseId,
    String actor,
    Map<String, dynamic> payload,
  ) async {
    final result = await Supabase.instance.client.rpc(
      'submit_resident_sos',
      params: {
        'p_id': caseId,
        'p_expected_resident_id': actor,
        'p_payload': payload,
      },
    );

    if (result is! Map ||
        result['id']?.toString() != caseId ||
        !const ['applied', 'already_applied'].contains(result['result'])) {
      throw StateError('The server did not return a valid SOS receipt.');
    }
  }

  /// Uploads the photo of an SOS that was already received, then links it.
  Future<void> uploadPhoto(Map<String, dynamic> data) async {
    final actor = data['actor_id'];
    final caseId = data['case_id'];
    final encodedPhoto = data['photo_base64'];

    if (actor is! String || caseId is! String || encodedPhoto is! String) {
      throw StateError('Queued SOS photo data is invalid.');
    }

    final client = Supabase.instance.client;

    void checkActor() {
      if (client.auth.currentUser?.id != actor) {
        throw StateError(
          'Sign in with the original account to sync this SOS photo.',
        );
      }
    }

    checkActor();

    final Uint8List bytes;
    try {
      bytes = base64Decode(encodedPhoto);
    } on FormatException {
      throw StateError('Queued SOS photo data is corrupted.');
    }

    final expectedPath = '$actor/$caseId/photo.jpg';

    if (bytes.isEmpty || bytes.length > 5242880) {
      throw StateError('Queued SOS photo must be between 1 byte and 5 MB.');
    }

    if (data['photo_path'] != expectedPath) {
      throw StateError('Queued SOS photo path does not match its case ID.');
    }

    final bucket = client.storage.from('incident-photos');

    try {
      await bucket.uploadBinary(
        expectedPath,
        bytes,
        fileOptions: const FileOptions(
          contentType: 'image/jpeg',
          upsert: false,
        ),
      );
    } on StorageException {
      checkActor();

      // A retry is accepted only if the existing object is byte-identical.
      final existingBytes = await bucket.download(expectedPath);
      if (!_sameBytes(existingBytes, bytes)) {
        throw StateError('Stored SOS photo differs from this case.');
      }
    }

    checkActor();

    await client.rpc('attach_sos_photo', params: {'p_id': caseId});
  }

  bool _sameBytes(Uint8List first, Uint8List second) {
    if (first.length != second.length) return false;

    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }

    return true;
  }
}
