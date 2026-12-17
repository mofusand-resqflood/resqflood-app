// ResQFlood | Shelter Manager | Pledge
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/aid_pledge.dart';

/// Thrown when a signed-in shelter manager's pledge could not be saved.
/// The sheet shows [message] instead of pretending the pledge was registered.
class PledgeSaveException implements Exception {
  const PledgeSaveException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Service for creating and observing aid pledges (RQF-427).
class PledgeService {
  PledgeService({
    this._clientOverride,
    this.overrideCreate,
  });

  static final PledgeService instance = PledgeService();

  final SupabaseClient? _clientOverride;

  /// Optional test hook to intercept persistence in unit/widget tests.
  final Future<AidPledge> Function(AidPledge pledge)? overrideCreate;

  /// Reactive list of pledges registered during the active session.
  final ValueNotifier<List<AidPledge>> pledgesNotifier =
      ValueNotifier<List<AidPledge>>(const []);

  List<AidPledge> get pledges => List.unmodifiable(pledgesNotifier.value);

  SupabaseClient? get _client {
    if (_clientOverride != null) return _clientOverride;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Creates and registers a new aid pledge with status [AidPledge.statusOffered].
  Future<AidPledge> create(AidPledge draft) async {
    if (draft.aidType.trim().isEmpty) {
      throw ArgumentError('Aid type is required.');
    }
    if (draft.quantity <= 0) {
      throw ArgumentError('Quantity must be greater than zero.');
    }
    if (draft.targetArea.trim().isEmpty) {
      throw ArgumentError('Target area is required.');
    }
    if (draft.destinationPps.trim().isEmpty) {
      throw ArgumentError('Destination PPS is required.');
    }

    final normalized = draft.copyWith(
      id: draft.id ?? 'pledge-${DateTime.now().microsecondsSinceEpoch}',
      status: AidPledge.statusOffered,
      createdAt: draft.createdAt ?? DateTime.now(),
    );

    if (overrideCreate != null) {
      final created = await overrideCreate!(normalized);
      final withStatus = created.copyWith(status: AidPledge.statusOffered);
      _recordLocally(withStatus);
      return withStatus;
    }

    final persisted = await _persistToSupabaseIfAvailable(normalized);
    _recordLocally(persisted);
    return persisted;
  }

  void _recordLocally(AidPledge pledge) {
    final updated = [
      pledge,
      ...pledgesNotifier.value.where((p) => p.id != pledge.id),
    ];
    pledgesNotifier.value = updated;
  }

  /// Clears session-cached pledges (helpful in tests).
  void clearLocalCache() {
    pledgesNotifier.value = const [];
  }

  /// Saves to Supabase when a manager is signed in. Without Supabase or a
  /// signed-in user (tests, offline demo) the pledge stays in the session list.
  /// A signed-in manager whose pledge the database refuses gets a clear error,
  /// so the form never claims a pledge was registered when it was not.
  Future<AidPledge> _persistToSupabaseIfAvailable(AidPledge pledge) async {
    final db = _client;
    if (db == null) return pledge;

    final user = db.auth.currentUser;
    if (user == null) return pledge;

    try {
      var orgId = pledge.organisationId;
      var shelterId = pledge.shelterId;

      if (orgId == null || shelterId == null) {
        final managerRow = await db
            .from('shelter_managers')
            .select('organisation_id, shelter_id')
            .eq('id', user.id)
            .maybeSingle();

        if (managerRow != null) {
          orgId ??= managerRow['organisation_id']?.toString();
          shelterId ??= managerRow['shelter_id']?.toString();
        }
      }

      if (orgId == null || shelterId == null) {
        throw const PledgeSaveException(
          'Your account is not linked to a shelter yet, so the pledge '
          'could not be saved.',
        );
      }

      final extendedPayload = pledge.toSupabaseExtendedInsert(
        organisationId: orgId,
        shelterId: shelterId,
        createdBy: user.id,
      );

      Map<String, dynamic> inserted;
      try {
        inserted = await db
            .from('aid_pledges')
            .insert(extendedPayload)
            .select()
            .single();
      } on PostgrestException catch (error) {
        // Older databases do not have the extra RQF-427 columns yet.
        if (error.code == 'PGRST204' || error.code == '42703') {
          final basePayload = pledge.toSupabaseBaseInsert(
            organisationId: orgId,
            shelterId: shelterId,
            createdBy: user.id,
          );
          inserted = await db
              .from('aid_pledges')
              .insert(basePayload)
              .select()
              .single();
        } else {
          rethrow;
        }
      }

      return pledge.copyWith(
        id: inserted['id']?.toString() ?? pledge.id,
        organisationId: orgId,
        shelterId: shelterId,
        status: AidPledge.statusOffered,
        createdAt: DateTime.tryParse(inserted['created_at']?.toString() ?? '')
                ?.toLocal() ??
            pledge.createdAt,
      );
    } on PledgeSaveException {
      rethrow;
    } on PostgrestException catch (error) {
      throw PledgeSaveException('Could not save the pledge: ${error.message}');
    } catch (error) {
      throw PledgeSaveException('Could not save the pledge: $error');
    }
  }
}
 