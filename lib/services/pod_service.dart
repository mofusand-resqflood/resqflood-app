// ResQFlood | Shelter Manager | Deliver: proof of delivery (RQF-423)
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_error.dart';
import '../core/submit_guard.dart';
import 'convoy_service.dart';

/// An open aid pledge of the shelter that a convoy can fulfil.
class PledgeOption {
  const PledgeOption({required this.id, required this.label});

  final String id;
  final String label;
}

/// RQF-450: a failed submission, with the kind of error for the banner.
class PodException extends ConvoyStepException {
  PodException(this.error) : super(error.message);

  final AppError error;
}

/// What was sent, so that a retry can be told from a changed form.
class _PodAttempt {
  _PodAttempt({
    required this.convoyId,
    required this.receivedBy,
    required this.photo,
    required this.signature,
    required this.aidPledgeId,
    required this.notes,
  });

  final String key = IdempotencyKeys.newKey();
  final String convoyId;
  final String receivedBy;
  final Uint8List photo;
  final Uint8List signature;
  final String? aidPledgeId;
  final String? notes;

  bool sameAs(_PodAttempt other) =>
      convoyId == other.convoyId &&
      receivedBy == other.receivedBy &&
      aidPledgeId == other.aidPledgeId &&
      notes == other.notes &&
      listEquals(photo, other.photo) &&
      listEquals(signature, other.signature);
}

/// Proof of delivery.
///
/// RQF-438: accepted only after the unloading checklist is confirmed.
/// RQF-423: needs a handover photo, the receiving officer and a signature.
/// The database function `complete_delivery` saves everything in one
/// transaction and refuses a second submission.
/// RQF-450: a second tap joins the first one, and a retry of the same form
/// uses the same idempotency key and the same file names.
class PodService {
  PodService({SupabaseClient? client}) : _override = client;

  static const String bucket = 'proof-of-delivery';
  static const Duration uploadTimeout = Duration(seconds: 60);
  static const Duration requestTimeout = Duration(seconds: 20);

  /// Tests pass their own client. The app uses the shared one.
  final SupabaseClient? _override;
  final SubmitGuard _guard = SubmitGuard();
  _PodAttempt? _lastAttempt;

  SupabaseClient get _db => _override ?? Supabase.instance.client;

  /// Pledges of the convoy's shelter that are not delivered or cancelled.
  Future<List<PledgeOption>> openPledges(String convoyId) async {
    final convoy = await _db
        .from('convoys')
        .select('shelter_id')
        .eq('id', convoyId)
        .single();
    final rows = await _db
        .from('aid_pledges')
        .select('id, item_name, quantity, unit')
        .eq('shelter_id', convoy['shelter_id'] as String)
        .inFilter('status', ['pledged', 'in_transit'])
        .order('created_at', ascending: false);
    return [
      for (final row in rows)
        PledgeOption(
          id: row['id'] as String,
          label:
              '${(row['item_name'] as String).split(' [').first} · '
              '${_number(row['quantity'] as num)} ${row['unit']}',
        ),
    ];
  }

  static String _number(num value) =>
      value == value.roundToDouble() ? '${value.round()}' : '$value';

  /// Uploads the photo and signature, then completes the delivery of
  /// [convoyId]. Throws [ConvoyStepException] with a short message.
  Future<void> submitProofOfDelivery({
    required String convoyId,
    required String receivedBy,
    required Uint8List photoBytes,
    required Uint8List signatureBytes,
    String? aidPledgeId,
    String? notes,
  }) => _guard.run(
    convoyId,
    () => _submitOnce(
      convoyId: convoyId,
      receivedBy: receivedBy,
      photoBytes: photoBytes,
      signatureBytes: signatureBytes,
      aidPledgeId: aidPledgeId,
      notes: notes,
    ),
  );

  Future<void> _submitOnce({
    required String convoyId,
    required String receivedBy,
    required Uint8List photoBytes,
    required Uint8List signatureBytes,
    required String? aidPledgeId,
    required String? notes,
  }) async {
    final name = receivedBy.trim();
    if (photoBytes.isEmpty) {
      throw const ConvoyStepException('Please take a handover photo.');
    }
    if (name.isEmpty) {
      throw const ConvoyStepException(
        'Please enter the receiving officer name.',
      );
    }
    if (signatureBytes.isEmpty) {
      throw const ConvoyStepException('Please sign in the signature box.');
    }
    if (_db.auth.currentUser == null) {
      throw const ConvoyStepException(
        'Please sign in again to submit proof of delivery.',
      );
    }

    // RQF-450: the same form again is a retry. A changed form is new, and
    // the server refuses it when the first one was already saved.
    var attempt = _PodAttempt(
      convoyId: convoyId,
      receivedBy: name,
      photo: photoBytes,
      signature: signatureBytes,
      aidPledgeId: aidPledgeId,
      notes: notes,
    );
    final last = _lastAttempt;
    if (last != null && last.sameAs(attempt)) attempt = last;
    _lastAttempt = attempt;

    final photoPath = '$convoyId/${attempt.key}_photo.jpg';
    final signaturePath = '$convoyId/${attempt.key}_signature.png';

    try {
      await _upload(photoPath, photoBytes, 'image/jpeg');
      await _upload(signaturePath, signatureBytes, 'image/png');
      await _db
          .rpc(
            'complete_delivery',
            params: {
              'p_convoy_id': convoyId,
              'p_received_by': name,
              'p_photo_path': photoPath,
              'p_signature_path': signaturePath,
              'p_aid_pledge_id': aidPledgeId,
              'p_notes': notes,
              'p_idempotency_key': attempt.key,
            },
          )
          .timeout(requestTimeout);
    } on StorageException catch (error) {
      throw PodException(
        AppError.from(
          error,
          fallback: 'Could not upload the proof. Please try again.',
        ),
      );
    } catch (error) {
      throw PodException(
        AppError.from(
          error,
          fallback: 'Could not save proof of delivery. Please try again.',
        ),
      );
    }
  }

  Future<void> _upload(String path, Uint8List bytes, String type) async {
    try {
      await _db.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: type),
          )
          .timeout(uploadTimeout);
    } on StorageException catch (error) {
      // An earlier try of this same form already saved this file.
      final exists =
          error.statusCode == '409' ||
          error.message.toLowerCase().contains('already exists');
      if (!exists) rethrow;
    }
  }
}
