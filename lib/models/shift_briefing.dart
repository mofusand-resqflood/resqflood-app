// ResQFlood | First Responder | Reports (RQF-383)

/// Snapshot of logged shift data used to generate a handover briefing.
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
  final List<String> equipmentProblems;

  Map<String, dynamic> toJson() => {
        'shift_start': shiftStart.toUtc().toIso8601String(),
        'shift_end': shiftEnd.toUtc().toIso8601String(),
        'cases': cases,
        'open_issues': openIssues,
        'road_changes': roadChanges,
        'equipment_problems': equipmentProblems,
      };
}

/// Generated and persisted AI shift handover briefing.
class ShiftBriefing {
  const ShiftBriefing({
    this.id,
    required this.shiftStart,
    required this.shiftEnd,
    required this.summaryText,
    this.usedAi = false,
    this.sourceSnapshot = const {},
    required this.createdAt,
  });

  final String? id;
  final DateTime shiftStart;
  final DateTime shiftEnd;
  final String summaryText;
  final bool usedAi;
  final Map<String, dynamic> sourceSnapshot;
  final DateTime createdAt;

  ShiftBriefing copyWith({
    String? id,
    String? summaryText,
    bool? usedAi,
  }) =>
      ShiftBriefing(
        id: id ?? this.id,
        shiftStart: shiftStart,
        shiftEnd: shiftEnd,
        summaryText: summaryText ?? this.summaryText,
        usedAi: usedAi ?? this.usedAi,
        sourceSnapshot: sourceSnapshot,
        createdAt: createdAt,
      );

  factory ShiftBriefing.fromJson(Map<String, dynamic> json) => ShiftBriefing(
        id: json['id'] as String?,
        shiftStart: DateTime.parse(json['shift_start'] as String),
        shiftEnd: DateTime.parse(json['shift_end'] as String),
        summaryText: (json['summary_text'] as String?) ?? '',
        usedAi: (json['used_ai'] as bool?) ?? false,
        sourceSnapshot:
            (json['source_snapshot'] as Map<String, dynamic>?) ?? const {},
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toInsertJson({String? createdBy}) => {
        'created_by': ?createdBy,
        'shift_start': shiftStart.toUtc().toIso8601String(),
        'shift_end': shiftEnd.toUtc().toIso8601String(),
        'summary_text': summaryText,
        'used_ai': usedAi,
        'source_snapshot': sourceSnapshot,
      };
}
