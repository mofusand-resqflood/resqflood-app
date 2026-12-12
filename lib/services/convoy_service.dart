// ResQFlood | Shelter Manager | Deliver
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/convoy.dart';

/// Convoy and step updates.
///
/// Row Level Security on `convoys` and `convoy_steps` already limits rows to
/// the signed-in manager's own shelter, so no shelter filter is needed here.
class ConvoyService {
  SupabaseClient get _db => Supabase.instance.client;

  /// Live stream of the shelter's active convoy (planned or en route).
  ///
  /// Emits `null` when there is no active convoy. When several are active,
  /// the newest one is used.
  Stream<Convoy?> watchActiveConvoy() {
    return _db
        .from('convoys')
        .stream(primaryKey: ['id'])
        .inFilter('status', ['planned', 'en_route'])
        .order('created_at', ascending: false)
        .asyncMap((rows) async {
          if (rows.isEmpty) return null;
          final convoy = Convoy.fromJson(rows.first);
          if (!convoy.isActive) return null;
          return convoy.copyWith(steps: await _fetchSteps(convoy.id));
        });
  }

  Future<List<ConvoyStep>> _fetchSteps(String convoyId) async {
    try {
      final rows = await _db
          .from('convoy_steps')
          .select('step_order, label, status')
          .eq('convoy_id', convoyId)
          .order('step_order', ascending: true);
      return rows.map(ConvoyStep.fromJson).toList();
    } catch (_) {
      // Steps are optional: the card falls back to the convoy status.
      return const [];
    }
  }
}