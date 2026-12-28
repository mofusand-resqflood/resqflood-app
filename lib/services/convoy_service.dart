// ResQFlood | Shelter Manager | Deliver
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/convoy.dart';
import '../models/convoy_cargo_item.dart';

/// Thrown when a delivery step change is not allowed or cannot be saved.
/// [message] is short and safe to show to the user.
class ConvoyStepException implements Exception {
  const ConvoyStepException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Convoy and step updates.
///
/// Row Level Security on `convoys` and `convoy_steps` already limits rows to
/// the signed-in manager's own shelter, so no shelter filter is needed here.
class ConvoyService {
  SupabaseClient get _db => Supabase.instance.client;

  static const String _stepColumns = 'step_order, label, status, updated_at';

  /// Live stream of the shelter's active convoy (planned or en route).
  ///
  /// Emits `null` when there is no active convoy. When several are active,
  /// the newest one is used. [updateStep] also updates the convoy row, so
  /// every step change reaches this stream in real time.
  ///
  /// RQF-422: the stream does NOT filter by status on the server. A server
  /// filter hides the update when a convoy becomes `arrived` (Delivered),
  /// so Home would keep showing the old step. The active convoy is picked
  /// here instead, so Home switches to "No active delivery" at once.
  Stream<Convoy?> watchActiveConvoy() {
    return _db
        .from('convoys')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .asyncMap((rows) async {
          for (final row in rows) {
            final convoy = Convoy.fromJson(row);
            if (!convoy.isActive) continue;
            return convoy.copyWith(steps: await _fetchSteps(convoy.id));
          }
          return null;
        });
  }

  Future<List<ConvoyStep>> _fetchSteps(String convoyId) async {
    try {
      final rows = await _db
          .from('convoy_steps')
          .select(_stepColumns)
          .eq('convoy_id', convoyId)
          .order('step_order', ascending: true);
      return rows.map(ConvoyStep.fromJson).toList();
    } catch (_) {
      // Steps are optional: the card falls back to the convoy status.
      return const [];
    }
  }

  // ---------------------------------------------------------------------
  // RQF-422: update delivery progress, forward only, with timestamps.
  // ---------------------------------------------------------------------

  /// Convoy status that matches a reached step (1 to 5).
  ///
  /// Loaded = planned, Departed Depot to Arrived at PPS = en_route,
  /// Delivered = arrived (the convoy is finished).
  static String convoyStatusForStep(int stepOrder) {
    if (stepOrder <= 1) return 'planned';
    if (stepOrder >= Convoy.totalSteps) return 'arrived';
    return 'en_route';
  }

  /// The later of two convoy statuses (planned, en_route, arrived).
  static String laterConvoyStatus(String current, String next) {
    const order = ['planned', 'en_route', 'arrived'];
    final a = order.indexOf(current);
    final b = order.indexOf(next);
    return b > a ? next : current;
  }

  /// Number of steps reached in a row from step 1 (0 to 5).
  static int reachedCount(List<ConvoyStep> steps) {
    return Convoy(
      id: '',
      code: '',
      status: 'planned',
      steps: steps,
    ).currentStep;
  }

  /// Returns null when [requested] is the next step after [reached],
  /// otherwise a short reason why the change is blocked.
  static String? checkStepChange({
    required int reached,
    required int requested,
  }) {
    final total = Convoy.totalSteps;
    if (requested < 1 || requested > total) {
      return 'Unknown step $requested.';
    }
    if (reached >= total) {
      return 'This delivery is already complete.';
    }
    if (requested <= reached) {
      return '"${kDeliveryStepNames[requested - 1]}" is already done. '
          'Steps cannot go back.';
    }
    if (requested > reached + 1) {
      return 'Finish "${kDeliveryStepNames[reached]}" first. '
          'Steps cannot be skipped.';
    }
    return null;
  }

  /// Marks step [stepOrder] (1 to 5) of convoy [convoyId] as reached.
  ///
  /// - Only the next step is allowed (no skipping, no going back). The
  ///   check uses fresh rows from the database, not the screen.
  /// - The time is set by the database (`convoy_steps.updated_at`, server
  ///   clock) and returned in the result.
  /// - Missing step rows (1 to 5) are created first with the names in
  ///   [kDeliveryStepNames].
  /// - The convoy row is updated too, so Home and other devices that
  ///   watch `convoys` in real time refresh at once.
  ///
  /// Throws [ConvoyStepException] when the change is blocked or fails.
  Future<ConvoyStep> updateStep({
    required String convoyId,
    required int stepOrder,
  }) async {
    try {
      final convoyRow = await _db
          .from('convoys')
          .select('id, organisation_id, shelter_id, status')
          .eq('id', convoyId)
          .maybeSingle();
      if (convoyRow == null) {
        throw const ConvoyStepException('Delivery not found.');
      }
      if (convoyRow['status'] == 'cancelled') {
        throw const ConvoyStepException('This delivery was cancelled.');
      }

      var steps = await _loadSteps(convoyId);
      final missing = _missingOrders(steps);
      if (missing.isNotEmpty) {
        await _createSteps(convoyRow, missing);
        steps = await _loadSteps(convoyId);
      }

      final blocked = checkStepChange(
        reached: reachedCount(steps),
        requested: stepOrder,
      );
      if (blocked != null) throw ConvoyStepException(blocked);

      // RQF-438: a convoy cannot be marked Delivered before the unloading
      // checklist is confirmed and proof of delivery is signed. The database
      // only accepts a proof of delivery after the checklist is confirmed.
      if (stepOrder >= Convoy.totalSteps && !await isPodSigned(convoyId)) {
        throw const ConvoyStepException(
          'Confirm the unloading checklist and sign proof of delivery '
          'before marking Delivered.',
        );
      }

      // Only a pending row changes. If another device moved it first,
      // nothing is updated and the user is asked to refresh.
      final updated = await _db
          .from('convoy_steps')
          .update({'status': 'arrived'})
          .eq('convoy_id', convoyId)
          .eq('step_order', stepOrder)
          .eq('status', 'pending')
          .select(_stepColumns);
      if (updated.isEmpty) {
        throw const ConvoyStepException(
          'This step was already changed on another device. '
          'Please wait for the screen to refresh.',
        );
      }

      // Convoy status never goes back either. Writing the row (even with
      // the same status) also sends the real-time event to Home.
      await _db
          .from('convoys')
          .update({
            'status': laterConvoyStatus(
              convoyRow['status'] as String? ?? 'planned',
              convoyStatusForStep(stepOrder),
            ),
          })
          .eq('id', convoyId);

      return ConvoyStep.fromJson(updated.first);
    } on ConvoyStepException {
      rethrow;
    } on PostgrestException catch (error) {
      // Includes the optional server guard (migration 017) messages.
      throw ConvoyStepException(
        error.message.isNotEmpty
            ? error.message
            : 'Could not save the step. Please try again.',
      );
    } catch (_) {
      throw const ConvoyStepException(
        'Could not save the step. Check your connection and try again.',
      );
    }
  }

  Future<List<ConvoyStep>> _loadSteps(String convoyId) async {
    final rows = await _db
        .from('convoy_steps')
        .select(_stepColumns)
        .eq('convoy_id', convoyId)
        .order('step_order', ascending: true);
    return rows.map(ConvoyStep.fromJson).toList();
  }

  static List<int> _missingOrders(List<ConvoyStep> steps) {
    final existing = steps.map((s) => s.stepOrder).toSet();
    return [
      for (var order = 1; order <= Convoy.totalSteps; order++)
        if (!existing.contains(order)) order,
    ];
  }

  Future<void> _createSteps(
    Map<String, dynamic> convoyRow,
    List<int> orders,
  ) async {
    // ON CONFLICT DO NOTHING: safe if another device created them first.
    await _db
        .from('convoy_steps')
        .upsert(
          [
            for (final order in orders)
              {
                'organisation_id': convoyRow['organisation_id'],
                'shelter_id': convoyRow['shelter_id'],
                'convoy_id': convoyRow['id'],
                'step_order': order,
                'label': kDeliveryStepNames[order - 1],
                'status': 'pending',
              },
          ],
          onConflict: 'convoy_id,step_order',
          ignoreDuplicates: true,
        );
  }

  // ---------------------------------------------------------------------
  // RQF-438: unloading checklist for the convoy cargo
  // ---------------------------------------------------------------------

  /// Live cargo list of a convoy (expected and received quantities).
  Stream<List<ConvoyCargoItem>> watchConvoyCargo(String convoyId) {
    return _db
        .from('convoy_cargo')
        .stream(primaryKey: ['id'])
        .eq('convoy_id', convoyId)
        .order('item_name', ascending: true)
        .map((rows) => rows.map(ConvoyCargoItem.fromJson).toList());
  }

  /// Live checklist summary of a convoy. Emits `null` until confirmed or
  /// started.
  Stream<UnloadingChecklist?> watchUnloadingChecklist(String convoyId) {
    return _db
        .from('convoy_unloading_checklists')
        .stream(primaryKey: ['id'])
        .eq('convoy_id', convoyId)
        .map(
          (rows) =>
              rows.isEmpty ? null : UnloadingChecklist.fromJson(rows.first),
        );
  }

  /// Saves one cargo line. Only the values that are given are changed.
  /// The database sets who checked the line and when.
  Future<void> updateCargoItem({
    required String cargoItemId,
    double? receivedQuantity,
    double? damagedQuantity,
    double? missingQuantity,
    String? storageNote,
    bool? isChecked,
  }) async {
    final patch = <String, dynamic>{
      'received_quantity': ?receivedQuantity,
      'damaged_quantity': ?damagedQuantity,
      'missing_quantity': ?missingQuantity,
      'storage_note': ?storageNote,
      'is_checked': ?isChecked,
    };
    if (patch.isEmpty) return;
    try {
      await _db.from('convoy_cargo').update(patch).eq('id', cargoItemId);
    } on PostgrestException catch (error) {
      throw ConvoyStepException(
        error.message.isNotEmpty
            ? error.message
            : 'Could not save this item. Please try again.',
      );
    }
  }

  /// Confirms the checklist. The database refuses it while a cargo line is
  /// still unchecked, and sets who confirmed and when.
  Future<void> confirmUnloadingChecklist({
    required String convoyId,
    String? generalNotes,
  }) async {
    try {
      await _db.from('convoy_unloading_checklists').upsert({
        'convoy_id': convoyId,
        'general_notes': generalNotes?.trim(),
        'is_complete': true,
      }, onConflict: 'convoy_id');
    } on PostgrestException catch (error) {
      throw ConvoyStepException(
        error.message.isNotEmpty
            ? error.message
            : 'Could not confirm the checklist. Please try again.',
      );
    }
  }

  Future<bool> isChecklistComplete(String convoyId) async {
    final row = await _db
        .from('convoy_unloading_checklists')
        .select('is_complete')
        .eq('convoy_id', convoyId)
        .maybeSingle();
    return row?['is_complete'] == true;
  }

  Future<bool> isPodSigned(String convoyId) async {
    final row = await _db
        .from('proof_of_delivery')
        .select('id')
        .eq('convoy_id', convoyId)
        .maybeSingle();
    return row != null;
  }
}
