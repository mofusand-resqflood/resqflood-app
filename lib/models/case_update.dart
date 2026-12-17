class CaseUpdate {
  final String id;
  final String caseId;
  final String message;
  final String updateType; // 'status', 'resident', 'note'
  final String? status;
  final String actorName;
  final String actorRole;
  final DateTime createdAt;
 
  CaseUpdate({
    required this.id,
    required this.caseId,
    required this.message,
    required this.updateType,
    this.status,
    required this.actorName,
    required this.actorRole,
    required this.createdAt,
  });
 
  factory CaseUpdate.fromJson(Map<String, dynamic> json) {
    return CaseUpdate(
      id: json['id']?.toString() ?? '',
      caseId: json['case_id']?.toString() ?? '',
      // Older resident updates keep their text in `note`.
      message: (json['message']?.toString().trim().isNotEmpty ?? false)
          ? json['message'].toString()
          : (json['note']?.toString() ?? ''),
      updateType: json['update_type']?.toString() ?? 'status',
      status: json['status']?.toString(),
      actorName: json['actor_name']?.toString() ?? 'System',
      actorRole: json['actor_role']?.toString() ?? 'system',
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString()).toLocal()
          : DateTime.now(),
    );
  }
 
  Map<String, dynamic> toJson() {
    return {
      'case_id': caseId,
      'message': message,
      'update_type': updateType,
      'status': status,
      'actor_name': actorName,
      'actor_role': actorRole,
    };
  }
 
  String get formattedRole {
    switch (actorRole.toLowerCase()) {
      case 'resident':
        return 'Resident';
      case 'dispatcher':
        return 'Dispatcher';
      case 'team_lead':
        return 'Team Lead';
      case 'field_responder':
      case 'first_responder':
        return 'Responder';
      default:
        return actorRole;
    }
  }
}