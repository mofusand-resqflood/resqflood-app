// ResQFlood | First Responder | Maps
//
// RQF-378: one road report as a responder sees it.
// RQF-388: electrical, swift-water and structural hazard tags on the map.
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
    this.hazardType,
    this.severity = 'medium',
    this.infrastructureTag,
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

  /// RQF-388 hazard choices.
  static const List<String> hazardTypes = [
    'fallen_power_line',
    'live_wire',
    'strong_current',
    'collapsed_structure',
    'culvert_damage',
  ];

  static const List<String> severities = [
    'critical',
    'high',
    'medium',
    'low',
  ];

  static const List<String> infrastructureTags = [
    'power_grid',
    'drainage_culvert',
    'bridge',
    'building_structure',
    'waterway',
    'road_surface',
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
  final String? hazardType;
  final String severity;
  final String? infrastructureTag;

  /// RQF-388: hazard classification.
  final String? hazardType;
  final String severity;
  final String? infrastructureTag;

  bool get isVerified => status == 'verified';
  bool get isHazard => hazardType != null && hazardType!.trim().isNotEmpty;

  String get hazardLabel {
    switch (hazardType) {
      case 'fallen_power_line':
        return 'Fallen Power Line';
      case 'live_wire':
        return 'Live Wire';
      case 'strong_current':
        return 'Strong Current';
      case 'collapsed_structure':
        return 'Collapsed Structure';
      case 'culvert_damage':
        return 'Culvert Damage';
      default:
        return (hazardType ?? '').replaceAll('_', ' ');
    }
  }

  String get severityLabel => severity.isEmpty
      ? 'Medium'
      : '${severity[0].toUpperCase()}${severity.substring(1)}';

  String get infrastructureLabel =>
      (infrastructureTag ?? '').replaceAll('_', ' ').trim();

  bool get isHazard => hazardType != null && hazardType!.trim().isNotEmpty;

  String get hazardLabel {
    switch (hazardType) {
      case 'fallen_power_line':
        return 'Fallen Power Line';
      case 'live_wire':
        return 'Live Wire';
      case 'strong_current':
        return 'Strong Current';
      case 'collapsed_structure':
        return 'Collapsed Structure';
      case 'culvert_damage':
        return 'Culvert Damage';
      default:
        return (hazardType ?? '').replaceAll('_', ' ');
    }
  }

  String get severityLabel => severity.toUpperCase();

  String get infrastructureLabel =>
      (infrastructureTag ?? '').replaceAll('_', ' ');

  /// IMPASSABLE when the water is high, something blocks the road, the note
  /// says so, or the pin is tagged as a hazard. Otherwise PASSABLE.
  bool get isImpassable =>
      isHazard ||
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
      hazardType: _readHazardType(json['hazard_type'], note),
      severity: _readSeverity(json['severity']),
      infrastructureTag: _readString(json['infrastructure_tag']),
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
      hazardType: _readHazardType(null, road.note),
      severity: _readSeverity(null),
      infrastructureTag: null,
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
      hazardType: hazardType,
      severity: severity,
      infrastructureTag: infrastructureTag,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'road_name': roadName,
      'status': status,
      'note': note,
      'water_level': waterLevel,
      'obstacle': obstacle,
      'latitude': latitude,
      'longitude': longitude,
      'verified_at': verifiedAt?.toIso8601String(),
      'hazard_type': hazardType,
      'severity': severity,
      'infrastructure_tag': infrastructureTag,
    };
  }

  static final RegExp _meters = RegExp(r'\b\d+(\.\d+)?\s*m(eters?)?\b');

  static String _readString(Object? value) {
    final text = (value ?? '').toString().trim();
    return text.isEmpty ? '' : text;
  }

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

  static String? _readHazardType(Object? column, String note) {
    final value = (column ?? '').toString().trim();
    if (value.isNotEmpty) return value;

    // Fallback when a hazard only exists in the note (offline queue / older rows).
    final words = note.toLowerCase();
    if (words.contains('live wire') || words.contains('live_wire')) {
      return 'live_wire';
    }
    if (words.contains('power line') || words.contains('power_line')) {
      return 'fallen_power_line';
    }
    if (words.contains('strong current') || words.contains('strong_current')) {
      return 'strong_current';
    }
    if (words.contains('collapsed structure') ||
        words.contains('collapsed_structure')) {
      return 'collapsed_structure';
    }
    if (words.contains('culvert')) return 'culvert_damage';
    return null;
  }

  static String _readSeverity(Object? column) {
    final value = (column ?? '').toString().trim().toLowerCase();
    if (severities.contains(value)) return value;
    return 'medium';
  }
}