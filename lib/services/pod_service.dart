import 'package:supabase_flutter/supabase_flutter.dart';

import 'convoy_service.dart';

class PodService {
  SupabaseClient get _db => Supabase.instance.client;

  /// RQF-438: blocks POD until the unloading checklist is confirmed.
  Future<void> submitProofOfDelivery({
    required String convoyId,
    required String receivedBy,
    String? notes,
    String? signature,
  }) async {
    final complete = await ConvoyService().isChecklistComplete(convoyId);
    if (!complete) {
      throw Exception(
        'Complete and confirm the unloading checklist before signing proof of delivery.',
      );
    }

    final userId = _db.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('Please sign in again to submit proof of delivery.');
    }

    await _db.from('proof_of_delivery').insert({
      'convoy_id': convoyId,
      'received_by': receivedBy.trim(),
      'notes': notes?.trim(),
      'signature': signature,
      'submitted_by': userId,
      'submitted_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}