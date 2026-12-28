// ResQFlood | Shelter Manager | Deliver: proof of delivery (RQF-423)
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'convoy_service.dart';

/// An open aid pledge of the shelter that a convoy can fulfil.
class PledgeOption {
  const PledgeOption({required this.id, required this.label});

  final String id;
  final String label;
}

/// Proof of delivery.
///
/// RQF-438: accepted only after the unloading checklist is confirmed.
/// RQF-423: needs a handover photo, the receiving officer and a signature.
/// The database function `complete_delivery` saves everything in one
/// transaction and refuses a second submission.
class PodService {
  static const String bucket = 'proof-of-delivery';

  SupabaseClient get _db => Supabase.instance.client;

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

    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final photoPath = '$convoyId/${stamp}_photo.jpg';
    final signaturePath = '$convoyId/${stamp}_signature.png';

    try {
      final files = _db.storage.from(bucket);
      await files.uploadBinary(
        photoPath,
        photoBytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      );
      await files.uploadBinary(
        signaturePath,
        signatureBytes,
        fileOptions: const FileOptions(contentType: 'image/png'),
      );
      await _db.rpc(
        'complete_delivery',
        params: {
          'p_convoy_id': convoyId,
          'p_received_by': name,
          'p_photo_path': photoPath,
          'p_signature_path': signaturePath,
          'p_aid_pledge_id': aidPledgeId,
          'p_notes': notes,
        },
      );
    } on PostgrestException catch (error) {
      // P0001 and 42501 carry the messages written in complete_delivery.
      throw ConvoyStepException(
        error.code == 'P0001' || error.code == '42501'
            ? error.message
            : 'Could not save proof of delivery. Please try again.',
      );
    } catch (_) {
      throw const ConvoyStepException(
        'Could not upload the proof. Check your connection and try again.',
      );
    }
  }
}
