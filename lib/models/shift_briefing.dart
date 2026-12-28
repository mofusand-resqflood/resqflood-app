// ResQFlood | First Responder | Reports (RQF-383)

/// Logged shift data used to write a handover briefing.
class ShiftBriefingData {
  const ShiftBriefingData({
    required this.shiftStart,
    required this.shiftEnd,
    this.cases = const [],
    this.openIssues = const [],
    this.roadChanges = const [],
    this.equipmentProblems = const [],
  });

  final DateTime shiftStart;
  final DateTime shiftEnd;
  final List<Map<String, dynamic>> cases;
  final List<Map<String, dynamic>> openIssues;
  final List<Map<String, dynamic>> roadChanges;
  final List<Map<String, dynamic>> equipmentProblems;

  /// Reads a row of the `v_shift_briefing_data` view.
  factory ShiftBriefingData.fromJson(
    Map<String, dynamic> json, {
    required DateTime shiftStart,
    required DateTime shiftEnd,
  }) {
    List<Map<String, dynamic>> list(String key) {
      final value = json[key];
      if (value is! List) return const [];
      return [
        for (final item in value)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    }

    return ShiftBriefingData(
      shiftStart: shiftStart,
      shiftEnd: shiftEnd,
      cases: list('cases'),
      openIssues: list('open_issues'),
      roadChanges: list('road_changes'),
      equipmentProblems: list('equipment_problems'),
    );
  }

  Map<String, dynamic> toJson() => {
    'cases': cases,
    'open_issues': openIssues,
    'road_changes': roadChanges,
    'equipment_problems': equipmentProblems,
  };
}

/// A handover briefing that can be edited and saved in `shift_logs`.
class ShiftBriefing {
  const ShiftBriefing({
    this.id,
    required this.shiftStart,
    required this.shiftEnd,
    required this.summaryText,
    this.usedAi = false,
    this.sourceSnapshot = const {},
  });

  final String? id;
  final DateTime shiftStart;
  final DateTime shiftEnd;
  final String summaryText;
  final bool usedAi;

  /// The logged data the text was written from.
  final Map<String, dynamic> sourceSnapshot;

  ShiftBriefing copyWith({String? id, String? summaryText}) => ShiftBriefing(
    id: id ?? this.id,
    shiftStart: shiftStart,
    shiftEnd: shiftEnd,
    summaryText: summaryText ?? this.summaryText,
    usedAi: usedAi,
    sourceSnapshot: sourceSnapshot,
  );

  Map<String, dynamic> toInsertJson({required String createdBy}) => {
    'created_by': createdBy,
    'shift_start': shiftStart.toUtc().toIso8601String(),
    'shift_end': shiftEnd.toUtc().toIso8601String(),
    'summary_text': summaryText,
    'used_ai': usedAi,
    'source_snapshot': sourceSnapshot,
  };
}
