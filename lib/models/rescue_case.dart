class RescueCase {
  final String id;
  final String caseRef;
  final String title;
  final String priority; // P1, P2, P3, P4
  final String status; // pending, assigned, in_progress, resolved
  final String? assignedTeamId;
  final double? latitude;
  final double? longitude;
  final bool isDuplicate;
  final bool isOfflineSync;
  final DateTime createdAt;

  RescueCase({
    required this.id,
    required this.caseRef,
    required this.title,
    required this.priority,
    required this.status,
    this.assignedTeamId,
    this.latitude,
    this.longitude,
    required this.isDuplicate,
    required this.isOfflineSync,
    required this.createdAt,
  });

  factory RescueCase.fromJson(Map<String, dynamic> json) {
    return RescueCase(
      id: json['id'] ?? '',
      caseRef: json['case_ref'] ?? 'UNKNOWN',
      title: json['title'] ?? 'No Title',
      priority: json['priority'] ?? 'P4',
      status: json['status'] ?? 'pending',
      assignedTeamId: json['assigned_team_id'],
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      isDuplicate: json['is_duplicate'] ?? false,
      isOfflineSync: json['is_offline_sync'] ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'case_ref': caseRef,
      'title': title,
      'priority': priority,
      'status': status,
      'assigned_team_id': assignedTeamId,
      'latitude': latitude,
      'longitude': longitude,
      'is_duplicate': isDuplicate,
      'is_offline_sync': isOfflineSync,
      'created_at': createdAt.toIso8601String(),
    };
  }
}