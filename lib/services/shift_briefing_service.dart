// ResQFlood | First Responder | Reports (RQF-383)
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shift_briefing.dart';

class ShiftBriefingException implements Exception {
  const ShiftBriefingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Writes the handover briefing with the `shift_briefing` Edge Function and
/// saves it in `shift_logs`. When the function fails, a rule-based summary is
/// built on the phone from the same logged data.
class ShiftBriefingService {
  ShiftBriefingService({
    Future<Object?> Function()? invokeFunction,
    Future<Map<String, dynamic>?> Function()? viewReader,
    Future<String> Function(Map<String, dynamic> row)? rowInserter,
    String? Function()? userIdReader,
    DateTime Function()? clock,
  }) : _invoke = invokeFunction,
       _readView = viewReader,
       _insert = rowInserter,
       _readUserId = userIdReader,
       _clock = clock ?? DateTime.now;

  final Future<Object?> Function()? _invoke;
  final Future<Map<String, dynamic>?> Function()? _readView;
  final Future<String> Function(Map<String, dynamic> row)? _insert;
  final String? Function()? _readUserId;
  final DateTime Function() _clock;

  SupabaseClient get _client => Supabase.instance.client;

  /// Briefing for the last 24 hours. Throws [ShiftBriefingException] when the
  /// logged data cannot be read, so an empty briefing is never made up.
  Future<ShiftBriefing> generate() async {
    final end = _clock();
    final start = end.subtract(const Duration(hours: 24));

    try {
      final body = await (_invoke ?? _invokeOnServer)().timeout(
        const Duration(seconds: 45),
      );
      if (body is Map &&
          body['summary_text'] is String &&
          body['data'] is Map) {
        return ShiftBriefing(
          shiftStart: start,
          shiftEnd: end,
          summaryText: body['summary_text'] as String,
          usedAi: body['used_ai'] == true,
          sourceSnapshot: Map<String, dynamic>.from(body['data'] as Map),
        );
      }
    } catch (_) {
      // Use the rule-based summary below.
    }

    final Map<String, dynamic>? row;
    try {
      row = await (_readView ?? _readViewOnServer)().timeout(
        const Duration(seconds: 12),
      );
    } catch (_) {
      throw const ShiftBriefingException(
        'Could not read the shift log. Check your connection and retry.',
      );
    }
    if (row == null) {
      throw const ShiftBriefingException(
        'Only approved responders can create a shift briefing.',
      );
    }

    final data = ShiftBriefingData.fromJson(
      row,
      shiftStart: start,
      shiftEnd: end,
    );
    return ShiftBriefing(
      shiftStart: start,
      shiftEnd: end,
      summaryText: buildLocalSummary(data),
      sourceSnapshot: data.toJson(),
    );
  }

  /// Saves the (edited) briefing and returns it with its new id.
  Future<ShiftBriefing> save(ShiftBriefing briefing) async {
    final userId = (_readUserId ?? () => _client.auth.currentUser?.id)();
    if (userId == null) {
      throw const ShiftBriefingException('Sign in again to save the briefing.');
    }
    try {
      final id = await (_insert ?? _insertOnServer)(
        briefing.toInsertJson(createdBy: userId),
      ).timeout(const Duration(seconds: 12));
      return briefing.copyWith(id: id);
    } catch (_) {
      throw const ShiftBriefingException(
        'Could not save to the shift log. Check your connection and retry.',
      );
    }
  }

  /// Rule-based handover summary made only from logged data.
  static String buildLocalSummary(ShiftBriefingData data) {
    String text(Object? value) => (value ?? '').toString().trim();

    String caseLine(Map<String, dynamic> c) {
      final note = text(c['latest_note']);
      return '- [${c['priority'] ?? '-'}] ${c['case_ref'] ?? 'Case'}: '
          '${c['title'] ?? 'Untitled'} (${c['status'] ?? 'unknown'})'
          '${note.isEmpty ? '' : ' - $note'}';
    }

    String roadLine(Map<String, dynamic> r) {
      final hazard = text(r['hazard_type']).replaceAll('_', ' ');
      final note = text(r['note']);
      return '- ${r['road_name'] ?? 'Road'} (${r['status'] ?? 'pending'}'
          '${hazard.isEmpty ? '' : ', $hazard, ${r['severity']}'})'
          '${note.isEmpty ? '' : ': $note'}';
    }

    String equipmentLine(Map<String, dynamic> e) {
      final notes = text(e['notes']);
      final readiness = text(e['readiness']);
      return '- ${e['name'] ?? 'Equipment'}: ${e['status'] ?? 'unknown'}'
          '${readiness.isEmpty || readiness == 'unchecked' ? '' : ', $readiness'}'
          '${notes.isEmpty ? '' : ' - $notes'}';
    }

    final lines = <String>[
      'SHIFT HANDOVER BRIEFING',
      'From ${_stamp(data.shiftStart)} to ${_stamp(data.shiftEnd)}',
    ];
    void section(
      String title,
      List<Map<String, dynamic>> items,
      String Function(Map<String, dynamic>) line,
    ) {
      lines
        ..add('')
        ..add('$title (${items.length})');
      if (items.isEmpty) {
        lines.add('- None logged.');
        return;
      }
      lines.addAll(items.take(20).map(line));
      if (items.length > 20) lines.add('- and ${items.length - 20} more.');
    }

    section('1. CASES THIS SHIFT', data.cases, caseLine);
    section('2. OPEN ISSUES', data.openIssues, caseLine);
    section('3. ROAD CHANGES', data.roadChanges, roadLine);
    section('4. EQUIPMENT PROBLEMS', data.equipmentProblems, equipmentLine);
    return lines.join('\n');
  }

  static String _stamp(DateTime time) {
    final t = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} '
        '${two(t.hour)}:${two(t.minute)}';
  }

  Future<Object?> _invokeOnServer() async =>
      (await _client.functions.invoke('shift_briefing', body: {})).data;

  Future<Map<String, dynamic>?> _readViewOnServer() =>
      _client.from('v_shift_briefing_data').select().maybeSingle();

  Future<String> _insertOnServer(Map<String, dynamic> row) async {
    final saved = await _client
        .from('shift_logs')
        .insert(row)
        .select('id')
        .single();
    return saved['id'].toString();
  }
}
