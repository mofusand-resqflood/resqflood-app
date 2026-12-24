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
      return const [];
    }
  }

  // ---------------------------------------------------------------------
  // RQF-422: update delivery progress, forward only, with timestamps.
  // ---------------------------------------------------------------------

  static String convoyStatusForStep(int stepOrder) {
    if (stepOrder <= 1) return 'planned';
    if (stepOrder >= Convoy.totalSteps) return 'arrived';
    return 'en_route';
  }

  static String laterConvoyStatus(String current, String next) {
    const order = ['planned', 'en_route', 'arrived'];
    final a = order.indexOf(current);
    final b = order.indexOf(next);
    return b > a ? next : current;
  }

  static int reachedCount(List<ConvoyStep> steps) {
    return Convoy(
      id: '',
      code: '',
      status: 'planned',
      steps: steps,
    ).currentStep;
  }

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
      if (stepOrder >= Convoy.totalSteps) {
        final checklistOk = await isChecklistComplete(convoyId);
        if (!checklistOk) {
          throw const ConvoyStepException(
            'Confirm the unloading checklist before marking Delivered.',
          );
        }
      }
      if (blocked != null) throw ConvoyStepException(blocked);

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
  // RQF-438: unloading checklist + cargo manifest
  // ---------------------------------------------------------------------

  Stream<List<ConvoyCargoItem>> watchConvoyCargo(String convoyId) {
    try {
      return _db
          .from('convoy_cargo')
          .stream(primaryKey: ['id'])
          .eq('convoy_id', convoyId)
          .order('item_name', ascending: true)
          .map((rows) =>
          rows.map((row) => ConvoyCargoItem.fromJson(row)).toList());
    } catch (_) {
      // Supabase not initialized (e.g. widget tests) — return empty.
      return Stream<List<ConvoyCargoItem>>.value(const []);
    }
  }

  Stream<UnloadingChecklist?> watchUnloadingChecklist(String convoyId) {
    try {
      return _db
          .from('convoy_unloading_checklists')
          .stream(primaryKey: ['id'])
          .eq('convoy_id', convoyId)
          .map((rows) {
        if (rows.isEmpty) return null;
        return UnloadingChecklist.fromJson(rows.first);
      });
    } catch (_) {
      return Stream<UnloadingChecklist?>.value(null);
    }
  }

  Future<void> updateCargoItem({
    required String cargoItemId,
    double? receivedQuantity,
    double? damagedQuantity,
    double? missingQuantity,
    String? storageNote,
    bool? isChecked,
  }) async {
    final userId = _db.auth.currentUser?.id;
    final patch = <String, dynamic>{};
    if (receivedQuantity != null) patch['received_quantity'] = receivedQuantity;
    if (damagedQuantity != null) patch['damaged_quantity'] = damagedQuantity;
    if (missingQuantity != null) patch['missing_quantity'] = missingQuantity;
    if (storageNote != null) patch['storage_note'] = storageNote;
    if (isChecked != null) {
      patch['is_checked'] = isChecked;
      patch['checked_by'] = isChecked ? userId : null;
      patch['checked_at'] =
      isChecked ? DateTime.now().toUtc().toIso8601String() : null;
    }
    if (patch.isEmpty) return;
    await _db.from('convoy_cargo').update(patch).eq('id', cargoItemId);
  }

  Future<void> confirmUnloadingChecklist({
    required String convoyId,
    String? generalNotes,
  }) async {
    final userId = _db.auth.currentUser?.id;
    if (userId == null) {
      throw const ConvoyStepException('Please sign in again.');
    }

    final existing = await _db
        .from('convoy_unloading_checklists')
        .select('id')
        .eq('convoy_id', convoyId)
        .maybeSingle();

    final payload = {
      'general_notes': generalNotes?.trim(),
      'is_complete': true,
      'confirmed_by': userId,
      'confirmed_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (existing == null) {
      await _db.from('convoy_unloading_checklists').insert({
        'convoy_id': convoyId,
        ...payload,
      });
    } else {
      await _db
          .from('convoy_unloading_checklists')
          .update(payload)
          .eq('id', existing['id']);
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
}