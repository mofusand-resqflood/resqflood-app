// ResQFlood | Shelter Manager | Deliver
import 'package:supabase_flutter/supabase_flutter.dart';

import 'convoy_service.dart';

/// Proof of delivery.
///
/// RQF-438: a proof of delivery is accepted only after the unloading
/// checklist of the convoy is confirmed. The app checks it first to show a
/// clear message, and the database enforces it too.
class PodService {
  SupabaseClient get _db => Supabase.instance.client;

  /// Saves the proof of delivery of [convoyId].
  /// Throws [ConvoyStepException] with a short message when it is blocked.
  Future<void> submitProofOfDelivery({
    required String convoyId,
    required String receivedBy,
    String? notes,
  }) async {
    final name = receivedBy.trim();
    if (name.isEmpty) {
      throw const ConvoyStepException(
        'Please enter the name of the person receiving.',
      );
    }
    final userId = _db.auth.currentUser?.id;
    if (userId == null) {
      throw const ConvoyStepException(
        'Please sign in again to submit proof of delivery.',
      );
    }
    if (!await ConvoyService().isChecklistComplete(convoyId)) {
      throw const ConvoyStepException(
        'Complete and confirm the unloading checklist before signing proof '
        'of delivery.',
      );
    }

    try {
      await _db.from('proof_of_delivery').insert({
        'convoy_id': convoyId,
        'received_by': name,
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
        'submitted_by': userId,
      });
    } on PostgrestException catch (error) {
      throw ConvoyStepException(
        error.code == '23505'
            ? 'Proof of delivery was already signed for this convoy.'
            : 'Could not save proof of delivery. Please try again.',
      );
    }
  }
}
