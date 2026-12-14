class RoadStatus {
  final String id;
  final String roadName;
  final String status; // 'pending', 'verified'
  final String note;
  final String? waterLevel;
  final String? obstacle;
  final double latitude;
  final double longitude;
  final String? photoUrl;
  final String reporterId;

  RoadStatus({
    required this.id,
    required this.roadName,
    required this.status,
    required this.note,
    this.waterLevel,
    this.obstacle,
    required this.latitude,
    required this.longitude,
    this.photoUrl,
    required this.reporterId,
  });

  // Determine if it's passable or impassable
  bool get isImpassable => obstacle != null && obstacle!.isNotEmpty || (waterLevel != null && waterLevel!.toLowerCase().contains('high'));

  factory RoadStatus.fromJson(Map<String, dynamic> json) {
    return RoadStatus(
      id: json['id'] ?? '',
      roadName: json['road_name'] ?? 'Unknown Road',
      status: json['status'] ?? 'pending',
      note: json['note'] ?? '',
      waterLevel: json['water_level'],
      obstacle: json['obstacle'],
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      photoUrl: json['photo_url'],
      reporterId: json['reporter_id'] ?? '',
    );
  }
}