import 'road_status.dart';

class BlockedRoad {
  final String id;
  final String roadName;
  final String note;
  final double latitude;
  final double longitude;
  final String status;
  final DateTime? verifiedAt;
  final String? hazardType;
  final String severity;
  final String? infrastructureTag;

  /// RQF-341: flood type, passability, water, route, detour, trust and votes.
  final FloodRoadInfo flood;

  BlockedRoad({
    required this.id,
    required this.roadName,
    required this.note,
    required this.latitude,
    required this.longitude,
    required this.status,
    this.verifiedAt,
    this.hazardType,
    this.severity = 'medium',
    this.infrastructureTag,
    this.flood = const FloodRoadInfo(),
  });

  /// RQF-341: official, checked by a responder, or only reported.
  RoadSourceType get source =>
      flood.source ??
      (status == 'verified'
          ? RoadSourceType.responderVerified
          : RoadSourceType.residentPending);

  /// RQF-341: the tier for colours and counters.
  PassabilityTier get displayTier => flood.isReopened
      ? PassabilityTier.passable
      : flood.passability ?? PassabilityTier.closedAll;

  /// RQF-341: a verified road without a passability tier (an older report, a
  /// fallen tree or a hazard) counts as closed to every vehicle.
  bool blocks(VehicleProfile vehicle) =>
      flood.isReopened ? false : flood.passability?.blocks(vehicle) ?? true;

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

  factory BlockedRoad.fromJson(Map<String, dynamic> json) {
    return BlockedRoad(
      id: json['id']?.toString() ?? '',
      roadName: json['road_name']?.toString() ?? 'Unknown Road',
      note: json['note']?.toString() ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      status: json['status']?.toString() ?? 'pending',
      verifiedAt: json['verified_at'] != null
          ? DateTime.tryParse(json['verified_at'].toString())?.toLocal()
          : null,
      hazardType: json['hazard_type']?.toString(),
      severity: json['severity']?.toString() ?? 'medium',
      infrastructureTag: json['infrastructure_tag']?.toString(),
      flood: FloodRoadInfo.fromJson(json),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'road_name': roadName,
      'note': note,
      'latitude': latitude,
      'longitude': longitude,
      'status': status,
      'verified_at': verifiedAt?.toIso8601String(),
      'hazard_type': hazardType,
      'severity': severity,
      'infrastructure_tag': infrastructureTag,
      ...flood.toJson(),
    };
  }
}
