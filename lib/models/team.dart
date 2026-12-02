class Team {
  final String id;
  final String name;
  final String zoneName;
  final String status; // 'available', 'deployed'

  Team({
    required this.id,
    required this.name,
    required this.zoneName,
    required this.status,
  });

  factory Team.fromJson(Map<String, dynamic> json) {
    return Team(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Unknown Team',
      zoneName: json['zone_name'] ?? 'No Zone',
      status: json['status'] ?? 'available',
    );
  }
}