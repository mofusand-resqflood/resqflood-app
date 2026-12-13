import 'package:supabase_flutter/supabase_flutter.dart';

typedef CaseUpdatesStreamFactory = Stream<List<Map<String, dynamic>>> Function(
  String requestId,
);

typedef ResidentUpdateWriter = Future<void> Function(
  String requestId,
  String note,
);

class CaseUpdateService {
  CaseUpdateService._()
    : _streamFactory = _createUpdatesStream,
      _residentUpdateWriter = _writeResidentUpdate;

  CaseUpdateService.forTesting({
    required CaseUpdatesStreamFactory streamFactory,
    required ResidentUpdateWriter residentUpdateWriter,
  }) : _streamFactory = streamFactory,
       _residentUpdateWriter = residentUpdateWriter;

  static final CaseUpdateService instance = CaseUpdateService._();

  final CaseUpdatesStreamFactory _streamFactory;
  final ResidentUpdateWriter _residentUpdateWriter;

  static Stream<List<Map<String, dynamic>>> _createUpdatesStream(
    String requestId,
  ) {
    return Supabase.instance.client
        .from('case_updates')
        .stream(primaryKey: ['id'])
        .eq('request_id', requestId);
  }

  static Future<void> _writeResidentUpdate(
    String requestId,
    String note,
  ) async {
    await Supabase.instance.client.from('case_updates').insert({
      'request_id': requestId,
      'status': null,
      'note': note,
    });
  }

  /// Sends a note-only update for the signed-in resident's active request.
  ///
  /// The database supplies author_id from auth.uid().
  /// This does not change the request's rescue status.
  Future<void> addResidentUpdate({
    required String requestId,
    required String note,
  }) async {
    final cleanRequestId = requestId.trim();
    final cleanNote = note.trim();

    if (cleanRequestId.isEmpty) {
      throw ArgumentError('Request ID cannot be empty.');
    }

    if (cleanNote.isEmpty) {
      throw ArgumentError('Update note cannot be empty.');
    }

    if (cleanNote.length > 4000) {
      throw ArgumentError('Update note is too long.');
    }

    await _residentUpdateWriter(cleanRequestId, cleanNote);
  }

  /// Returns the earliest recorded time for each of the four milestones.
  ///
  /// on_scene and transporting are included in the On the Way milestone.
  Stream<Map<String, DateTime>> watchMilestoneTimes(String requestId) {
    return _streamFactory(requestId).map((rows) {
      final updates = <({String status, DateTime createdAt})>[];

      for (final row in rows) {
        final status = row['status']?.toString().trim().toLowerCase();
        final createdAt = DateTime.tryParse(
          row['created_at']?.toString() ?? '',
        );

        if (status == null || createdAt == null) continue;

        updates.add((status: status, createdAt: createdAt));
      }

      updates.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final times = <String, DateTime>{};

      for (final update in updates) {
        final milestone = switch (update.status) {
          'acknowledged' => 'acknowledged',
          'assigned' => 'assigned',
          'on_the_way' || 'on_scene' || 'transporting' => 'on_the_way',
          'rescued' => 'rescued',
          _ => null,
        };

        if (milestone != null && !times.containsKey(milestone)) {
          times[milestone] = update.createdAt;
        }
      }

      return Map.unmodifiable(times);
    });
  }
}
