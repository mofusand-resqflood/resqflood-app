// ResQFlood | First Responder | Maps
//
// RQF-378: one road report as a responder sees it.
//
// A report has a status (pending or verified), a water level and an obstacle.
// Resident reports only fill the note, so the water level and obstacle fall
// back to words in the note when their own columns are empty.
//
// RQF-341: JKR-style flood fields (FloodRoadInfo), shared with BlockedRoad.

import 'package:flutter/material.dart';

import 'blocked_road.dart';

/// Reads the enum value with this database code, or null.
T? _byCode<T>(List<T> values, String Function(T) code, Object? value) {
  final text = '${value ?? ''}'.trim();
  for (final item in values) {
    if (code(item) == text) return item;
  }
  return null;
}

/// RQF-341: vehicle used for a route.
enum VehicleProfile {
  light('Light Vehicle', Icons.directions_car),
  highClearance('4WD High-Clearance', Icons.airport_shuttle),
  heavyLorry('Heavy Lorry', Icons.local_shipping);

  const VehicleProfile(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// RQF-341: who can still pass. The colour is the same on every map and card.
enum PassabilityTier {
  closedAll('closed_all', 'Closed to All Vehicles', Color(0xFFC62828)),
  closedLight(
    'closed_light',
    'Closed to Light Vehicles / 4WD Only',
    Color(0xFFD84315),
  ),
  oneLane('one_lane', 'One Lane Flooded / Caution', Color(0xFFFFA000)),
  passable('passable', 'Passable / Receded', Color(0xFF2E7D32));

  const PassabilityTier(this.code, this.label, this.color);

  final String code;
  final String label;
  final Color color;

  bool blocks(VehicleProfile vehicle) =>
      this == closedAll ||
      (this == closedLight && vehicle == VehicleProfile.light);

  /// Black text on amber, white on the darker colours.
  Color get onColor => this == oneLane ? Colors.black : Colors.white;

  IconData get icon => switch (this) {
    closedAll => Icons.block,
    closedLight => Icons.no_crash,
    oneLane => Icons.warning_amber_rounded,
    passable => Icons.check,
  };
}

enum FloodType {
  flashFlood('flash_flood', 'Flash Flood'),
  riverOverflow('river_overflow', 'River Overflow'),
  tidalFlood('tidal_flood', 'Tidal Flood'),
  standingWater('standing_receding_water', 'Standing/Receding Water');

  const FloodType(this.code, this.label);

  final String code;
  final String label;
}

enum WaterTrend {
  rising('rising', 'Rising', Icons.trending_up),
  stable('stable', 'Stable', Icons.trending_flat),
  receding('receding', 'Receding', Icons.trending_down);

  const WaterTrend(this.code, this.label, this.icon);

  final String code;
  final String label;
  final IconData icon;
}

enum DepthTier {
  ankle('ankle', 'Ankle'),
  knee('knee', 'Knee'),
  waist('waist', 'Waist'),
  aboveWaist('above_waist', 'Above waist');

  const DepthTier(this.code, this.label);

  final String code;
  final String label;

  /// Same limits as the import-jkr-flood-feed Edge Function.
  static DepthTier? fromCm(int? cm) {
    if (cm == null || cm <= 0) return null;
    if (cm <= 15) return ankle;
    if (cm <= 50) return knee;
    if (cm <= 100) return waist;
    return aboveWaist;
  }
}

enum FloodStage {
  activeFlood('active_flood', 'Active Flood'),
  monitoring('monitoring', 'Monitoring'),
  receding('receding', 'Receding'),
  reopened('reopened', 'Reopened');

  const FloodStage(this.code, this.label);

  final String code;
  final String label;
}

enum RoadCategory {
  federal('FT', 'Federal (FT)'),
  state('J', 'State (J)');

  const RoadCategory(this.code, this.label);

  final String code;
  final String label;
}

/// RQF-341: how far the information can be trusted. Set by the server.
enum RoadSourceType {
  officialJkr('official_jkr', 'Official JKR', Icons.account_balance),
  responderVerified('responder_verified', 'Responder Verified', Icons.verified),
  residentPending('resident_pending', 'Resident Pending', Icons.schedule);

  const RoadSourceType(this.code, this.label, this.icon);

  final String code;
  final String label;
  final IconData icon;

  Color get color => switch (this) {
    officialJkr => const Color(0xFF0D47A1),
    responderVerified => const Color(0xFF1B5E20),
    residentPending => const Color(0xFF616161),
  };
}

/// RQF-341: the flood fields of one road.
class FloodRoadInfo {
  const FloodRoadInfo({
    this.floodType,
    this.passability,
    this.trend,
    this.depthTier,
    this.depthCm,
    this.category,
    this.routeNumber,
    this.sectionKm,
    this.district,
    this.floodedLengthM,
    this.detourNote,
    this.stage = FloodStage.activeFlood,
    this.source,
    this.stillFloodedVotes = 0,
    this.waterRecededVotes = 0,
    this.needsRecheck = false,
    this.updatedAt,
  });

  final FloodType? floodType;

  /// Null for older reports and for roads that are not flooded.
  final PassabilityTier? passability;
  final WaterTrend? trend;
  final DepthTier? depthTier;
  final int? depthCm;
  final RoadCategory? category;
  final String? routeNumber;
  final String? sectionKm;
  final String? district;
  final int? floodedLengthM;
  final String? detourNote;
  final FloodStage stage;

  // Set by the server only.
  final RoadSourceType? source;
  final int stillFloodedVotes;
  final int waterRecededVotes;
  final bool needsRecheck;

  /// Time of the last road update. Residents can vote once for each update.
  final DateTime? updatedAt;

  bool get isReopened => stage == FloodStage.reopened;

  DepthTier? get depth => depthTier ?? DepthTier.fromCm(depthCm);

  /// "Knee (40 cm)", or null when it is not known.
  String? get depthLabel {
    final tier = depth;
    if (tier == null) return depthCm == null ? null : '$depthCm cm';
    return depthCm == null ? tier.label : '${tier.label} ($depthCm cm)';
  }

  /// "FT 001, KM 12.5", or null.
  String? get routeLabel {
    final parts = [?routeNumber ?? category?.code, ?sectionKm];
    return parts.isEmpty ? null : parts.join(', ');
  }

  FloodRoadInfo copyWith({PassabilityTier? passability, DepthTier? depthTier}) =>
      FloodRoadInfo(
        floodType: floodType,
        passability: passability ?? this.passability,
        trend: trend,
        depthTier: depthTier ?? this.depthTier,
        depthCm: depthCm,
        category: category,
        routeNumber: routeNumber,
        sectionKm: sectionKm,
        district: district,
        floodedLengthM: floodedLengthM,
        detourNote: detourNote,
        stage: stage,
        source: source,
        stillFloodedVotes: stillFloodedVotes,
        waterRecededVotes: waterRecededVotes,
        needsRecheck: needsRecheck,
        updatedAt: updatedAt,
      );

  static String? _text(Object? value) {
    final text = '${value ?? ''}'.trim();
    return text.isEmpty ? null : text;
  }

  static int? _int(Object? value) =>
      value is num ? value.round() : int.tryParse('${value ?? ''}');

  factory FloodRoadInfo.fromJson(Map<String, dynamic> json) => FloodRoadInfo(
    floodType: _byCode(FloodType.values, (v) => v.code, json['flood_type']),
    passability: _byCode(
      PassabilityTier.values,
      (v) => v.code,
      json['passability'],
    ),
    trend: _byCode(WaterTrend.values, (v) => v.code, json['water_trend']),
    depthTier: _byCode(DepthTier.values, (v) => v.code, json['depth_tier']),
    depthCm: _int(json['water_depth_cm']),
    category: _byCode(
      RoadCategory.values,
      (v) => v.code,
      json['road_category'],
    ),
    routeNumber: _text(json['route_number']),
    sectionKm: _text(json['section_km']),
    district: _text(json['district']),
    floodedLengthM: _int(json['flooded_length_m']),
    detourNote: _text(json['detour_note']),
    stage:
        _byCode(FloodStage.values, (v) => v.code, json['lifecycle_stage']) ??
        FloodStage.activeFlood,
    source: _byCode(RoadSourceType.values, (v) => v.code, json['source_type']),
    stillFloodedVotes: _int(json['still_flooded_votes']) ?? 0,
    waterRecededVotes: _int(json['water_receded_votes']) ?? 0,
    needsRecheck: json['needs_recheck'] == true,
    updatedAt: DateTime.tryParse('${json['flood_updated_at'] ?? ''}'),
  );

  /// Only the fields that a person can fill in.
  Map<String, dynamic> toEditableJson() => {
    'flood_type': floodType?.code,
    'passability': passability?.code,
    'water_trend': trend?.code,
    'depth_tier': depthTier?.code,
    'water_depth_cm': depthCm,
    'road_category': category?.code,
    'route_number': routeNumber,
    'section_km': sectionKm,
    'district': district,
    'flooded_length_m': floodedLengthM,
    'detour_note': detourNote,
    'lifecycle_stage': stage.code,
  };

  /// The filled-in fields of a new report. Empty when nothing was chosen.
  Map<String, dynamic> toReportJson() {
    final json = toEditableJson()..removeWhere((_, value) => value == null);
    if (stage == FloodStage.activeFlood) json.remove('lifecycle_stage');
    return json;
  }

  /// Everything, for the copy saved on the phone.
  Map<String, dynamic> toJson() => {
    ...toEditableJson(),
    'source_type': source?.code,
    'still_flooded_votes': stillFloodedVotes,
    'water_receded_votes': waterRecededVotes,
    'needs_recheck': needsRecheck,
    'flood_updated_at': updatedAt?.toUtc().toIso8601String(),
  };

  /// Names of the columns in [toEditableJson], used by the offline queue.
  static const List<String> editableColumns = [
    'flood_type',
    'passability',
    'water_trend',
    'depth_tier',
    'water_depth_cm',
    'road_category',
    'route_number',
    'section_km',
    'district',
    'flooded_length_m',
    'detour_note',
    'lifecycle_stage',
  ];
}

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
    this.flood = const FloodRoadInfo(),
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

  /// RQF-341: depth tier for a choice in [waterLevels].
  static DepthTier? depthTierFor(String waterLevel) => switch (waterLevel) {
    'Knee Deep' => DepthTier.knee,
    'Waist Deep' => DepthTier.waist,
    'High (Impassable)' => DepthTier.aboveWaist,
    _ => null,
  };

  /// RQF-341: careful first guess for a water level. The responder can change
  /// it before sending.
  static PassabilityTier? suggestedTier(String waterLevel) =>
      switch (depthTierFor(waterLevel)) {
        null => null,
        DepthTier.ankle => PassabilityTier.oneLane,
        DepthTier.knee => PassabilityTier.closedLight,
        DepthTier.waist || DepthTier.aboveWaist => PassabilityTier.closedAll,
      };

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

  /// RQF-341: flood type, passability, water, route, detour, trust and votes.
  final FloodRoadInfo flood;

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

  /// IMPASSABLE when the water is high, something blocks the road, or the
  /// note says so. Otherwise the road is PASSABLE.
  /// RQF-341: a chosen passability tier or a reopened road decides first.
  bool get isImpassable {
    if (flood.isReopened) return false;
    final tier = flood.passability;
    if (tier != null) return tier == PassabilityTier.closedAll;
    return impassableFor(waterLevel: waterLevel, obstacle: obstacle, note: note);
  }

  /// RQF-341: true when [vehicle] must not use this road.
  bool blocks(VehicleProfile vehicle) => flood.isReopened
      ? false
      : flood.passability?.blocks(vehicle) ?? isImpassable;

  /// RQF-341: the tier for the pin colour. Older reports have no tier.
  PassabilityTier get displayTier => flood.isReopened
      ? PassabilityTier.passable
      : flood.passability ??
            (isImpassable
                ? PassabilityTier.closedAll
                : waterLevel == 'None'
                ? PassabilityTier.passable
                : PassabilityTier.oneLane);

  RoadSourceType get source =>
      flood.source ??
      (isVerified
          ? RoadSourceType.responderVerified
          : RoadSourceType.residentPending);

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
      hazardType: (json['hazard_type'] ?? '').toString().trim().isEmpty
          ? null
          : json['hazard_type'].toString().trim(),
      severity: (json['severity'] ?? 'medium').toString(),
      infrastructureTag:
          (json['infrastructure_tag'] ?? '').toString().trim().isEmpty
              ? null
              : json['infrastructure_tag'].toString().trim(),
      flood: FloodRoadInfo.fromJson(json),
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
      hazardType: road.hazardType,
      severity: road.severity,
      infrastructureTag: road.infrastructureTag,
      flood: road.flood,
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
      flood: flood,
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
 