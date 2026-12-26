// ResQFlood | First Responder | Reports (RQF-383)
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shift_briefing.dart';

/// Loads logged shift data, invokes the `shift_briefing` Edge Function
/// (with a deterministic local fallback), and persists to `shift_logs`.
class ShiftBriefingService {
  ShiftBriefingService({this.client});

  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  /// Collects the last 24 hours of logged shift activity from the SQL view.
  Future<ShiftBriefingData> loadShiftData({
    DateTime? shiftStart,
    DateTime? shiftEnd,
    List<String> equipmentProblems = const [],
  }) async {
    final end = shiftEnd ?? DateTime.now();
    final start = shiftStart ?? end.subtract(const Duration(hours: 24));

    try {
      final row = await _supabase
          .from('v_shift_briefing_data')
          .select()
          .limit(1)
          .maybeSingle();

      if (row != null) {
        return ShiftBriefingData(
          shiftStart: start,
          shiftEnd: end,
          cases: _asMapList(row['cases']),
          openIssues: _asMapList(row['open_issues']),
          roadChanges: _asMapList(row['road_changes']),
          equipmentProblems: equipmentProblems,
        );
      }
    } catch (_) {
      // View may not be deployed yet; fall back to empty snapshot.
    }

    return ShiftBriefingData(
      shiftStart: start,
      shiftEnd: end,
      equipmentProblems: equipmentProblems,
    );
  }

  /// Calls the `shift_briefing` Edge Function; falls back to local summary
  /// using only the logged data if offline or unconfigured.
  Future<ShiftBriefing> generateBriefing(ShiftBriefingData data) async {
    try {
      final res = await _supabase.functions.invoke(
        'shift_briefing',
        body: data.toJson(),
      );

      final body = res.data;
      if (body is Map<String, dynamic> && body['summary_text'] is String) {
        return ShiftBriefing(
          shiftStart: data.shiftStart,
          shiftEnd: data.shiftEnd,
          summaryText: body['summary_text'] as String,
          usedAi: (body['used_ai'] as bool?) ?? false,
          sourceSnapshot: data.toJson(),
          createdAt: DateTime.now(),
        );
      }
    } catch (_) {
      // Fall back to deterministic summary below.
    }

    return ShiftBriefing(
      shiftStart: data.shiftStart,
      shiftEnd: data.shiftEnd,
      summaryText: buildLocalSummary(data),
      usedAi: false,
      sourceSnapshot: data.toJson(),
      createdAt: DateTime.now(),
    );
  }

  /// Saves (or updates) a shift briefing in `shift_logs`.
  Future<ShiftBriefing> saveBriefing(ShiftBriefing briefing) async {
    final userId = _supabase.auth.currentUser?.id;
    final payload = briefing.toInsertJson(createdBy: userId);

    final row = await _supabase
        .from('shift_logs')
        .insert(payload)
        .select()
        .single();

    return ShiftBriefing.fromJson(row);
  }

  /// Deterministic handover summary strictly from logged data.
  static String buildLocalSummary(ShiftBriefingData data) {
    final b = StringBuffer()
      ..writeln('SHIFT HANDOVER BRIEFING')
      ..writeln(
        'Window: ${data.shiftStart.toLocal()} to ${data.shiftEnd.toLocal()}',
      )
      ..writeln()
      ..writeln('1. CASES (${data.cases.length} logged)');

    if (data.cases.isEmpty) {
      b.writeln('- No cases logged in this shift.');
    } else {
      for (final c in data.cases.take(10)) {
        b.writeln(
          '- [${c['priority'] ?? '-'}] ${c['case_ref'] ?? c['id'] ?? 'Case'}: '
          '${c['title'] ?? 'Untitled'} (${c['status'] ?? 'unknown'})',
        );
      }
    }

    b
      ..writeln()
      ..writeln('2. OPEN ISSUES (${data.openIssues.length} unresolved)');
    if (data.openIssues.isEmpty) {
      b.writeln('- No open issues.');
    } else {
      for (final c in data.openIssues.take(10)) {
        b.writeln(
          '- [${c['priority'] ?? '-'}] ${c['case_ref'] ?? c['id'] ?? 'Case'}: '
          '${c['title'] ?? 'Untitled'}',
        );
      }
    }

    b
      ..writeln()
      ..writeln('3. ROAD & HAZARD CHANGES (${data.roadChanges.length})');
    if (data.roadChanges.isEmpty) {
      b.writeln('- No road changes logged.');
    } else {
      for (final r in data.roadChanges.take(10)) {
        final note = r['note'];
        b.writeln(
          '- ${r['road_name'] ?? r['hazard_type'] ?? 'Road'} '
          '(${r['severity'] ?? 'info'})'
          '${note != null && note.toString().isNotEmpty ? ': $note' : ''}',
        );
      }
    }

    b
      ..writeln()
      ..writeln('4. EQUIPMENT PROBLEMS (${data.equipmentProblems.length})');
    if (data.equipmentProblems.isEmpty) {
      b.writeln('- No equipment problems logged.');
    } else {
      for (final e in data.equipmentProblems) {
        b.writeln('- $e');
      }
    }

    return b.toString().trimRight();
  }

  static List<Map<String, dynamic>> _asMapList(dynamic value) {
    if (value is List) {
      return value.whereType<Map<String, dynamic>>().toList();
    }
    return const [];
  }
}
