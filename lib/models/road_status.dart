// ResQFlood | First Responder | Maps
//
// RQF-378: one road report as a responder sees it.
//
// A report has a status (pending or verified), a water level and an obstacle.
// Resident reports only fill the note, so the water level and obstacle fall
// back to words in the note when their own columns are empty.
 
import 'blocked_road.dart';
 
class RoadStatus {
  const RoadStatus({
    required this.id,
    required this.roadName,
    required this.status,
    this.note = '',
    this.waterLevel = 'None',
    this.obstacle = 'None',
    this.latitude = 0,
    this.longitude = 0,
    this.verifiedAt,
  });
 
  /// Choices on the report screen.
  static const List<String> waterLevels = [
    'None',
    'Knee Deep',
    'Waist Deep',
    'High (Impassable)',
  ];
 
  static const List<String> obstacles = [
    'None',
    'Fallen Tree',
    'Landslide',
    'Debris',
    'Vehicle',
  ];
 
  final String id;
  final String roadName;
 
  /// 'pending' or 'verified'.
  final String status;
  final String note;
  final String waterLevel;
  final String obstacle;
  final double latitude;
  final double longitude;
  final DateTime? verifiedAt;
 
  bool get isVerified => status == 'verified';
 
  /// IMPASSABLE when the water is high, something blocks the road, or the
  /// note says so. Otherwise the road is PASSABLE.
  bool get isImpassable =>
      impassableFor(waterLevel: waterLevel, obstacle: obstacle, note: note);
 
  static bool impassableFor({
    required String waterLevel,
    required String obstacle,
    String note = '',
  }) {
    final words = note.toLowerCase();
    return waterLevel == 'High (Impassable)' ||
        obstacle != 'None' ||
        words.contains('blocked') ||
        words.contains('impassable') ||
        words.contains('collapse');
  }
 
  /// The note that is saved with a report. It repeats the water level and
  /// obstacle in words, so they are not lost when a report is sent later from
  /// the offline queue (the queue keeps the note, road name and position).
  static String composeNote({
    required String waterLevel,
    required String obstacle,
    String note = '',
  }) {
    final parts = <String>[
      if (waterLevel != 'None') 'Water: $waterLevel',
      if (obstacle != 'None') 'Obstacle: $obstacle',
      if (note.trim().isNotEmpty) note.trim(),
    ];
    return parts.join('. ');
  }
 
  factory RoadStatus.fromJson(Map<String, dynamic> json) {
    final note = (json['note'] ?? '').toString();
    return RoadStatus(
      id: (json['id'] ?? '').toString(),
      roadName: (json['road_name'] ?? 'Unknown Road').toString(),
      status: (json['status'] ?? 'pending').toString(),
      note: note,
      waterLevel: _readWaterLevel(json['water_level'], note),
      obstacle: _readObstacle(json['obstacle'], note),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      verifiedAt: DateTime.tryParse((json['verified_at'] ?? '').toString()),
    );
  }
 
  /// The map still draws [BlockedRoad]; this reads the same road for the sheet.
  factory RoadStatus.fromBlockedRoad(BlockedRoad road) {
    return RoadStatus(
      id: road.id,
      roadName: road.roadName,
      status: road.status,
      note: road.note,
      waterLevel: _readWaterLevel(null, road.note),
      obstacle: _readObstacle(null, road.note),
      latitude: road.latitude,
      longitude: road.longitude,
      verifiedAt: road.verifiedAt,
    );
  }
 
  BlockedRoad toBlockedRoad() {
    return BlockedRoad(
      id: id,
      roadName: roadName,
      note: note,
      latitude: latitude,
      longitude: longitude,
      status: status,
      verifiedAt: verifiedAt,
    );
  }
 
  static final RegExp _meters = RegExp(r'\b\d+(\.\d+)?\s*m(eters?)?\b');
 
  static String _readWaterLevel(Object? column, String note) {
    final value = (column ?? '').toString().trim();
    if (value.isNotEmpty) return value;
 
    final words = note.toLowerCase();
    if (words.contains('waist')) return 'Waist Deep';
    if (words.contains('knee')) return 'Knee Deep';
    if (words.contains('high') || _meters.hasMatch(words)) {
      return 'High (Impassable)';
    }
    return 'None';
  }
 
  static String _readObstacle(Object? column, String note) {
    final value = (column ?? '').toString().trim();
    if (value.isNotEmpty) return value;
 
    final words = note.toLowerCase();
    if (words.contains('tree')) return 'Fallen Tree';
    if (words.contains('landslide')) return 'Landslide';
    if (words.contains('debris')) return 'Debris';
    if (words.contains('vehicle')) return 'Vehicle';
    if (words.contains('collapse')) return 'Road Collapse';
    return 'None';
  }
}
 