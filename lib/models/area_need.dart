// ResQFlood | Shelter Manager | Needs
import 'aid_pledge.dart';

/// Aggregated flood-relief need for an area / PPS (RQF-427 / RQF-414).
/// Contains only aggregated, privacy-safe data.
class AreaNeed {
  const AreaNeed({
    required this.id,
    required this.targetArea,
    required this.destinationPps,
    required this.aidType,
    required this.category,
    required this.quantityNeeded,
    required this.unit,
    required this.urgency,
    required this.evacueeCount,
    required this.accessAdvisory,
    this.recommendedConvoyRequirements = const [],
    this.notes = '',
    this.affectedHouseholds = 0,
    this.waterLevelMeters,
  });

  final String id;
  final String targetArea;
  final String destinationPps;
  final String aidType;
  final String category;
  final double quantityNeeded;
  final String unit;
  final String urgency;
  final int evacueeCount;
  final String accessAdvisory;
  final List<String> recommendedConvoyRequirements;
  final String notes;

  /// Aggregated household count (no personal data).
  final int affectedHouseholds;

  /// Aggregated water level in metres, if provided by the privacy view.
  final double? waterLevelMeters;

  /// Parses only aggregated privacy-safe columns from the `area_needs` view.
  factory AreaNeed.fromJson(Map<String, dynamic> json) {
    final reqRaw = json['recommended_convoy_requirements'] ??
        json['tags'] ??
        json['equipment_tags'];
    final reqs = reqRaw is List
        ? reqRaw.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    final access = (json['access_advisory'] ??
        json['road_accessibility'] ??
        '')
        .toString();

    // Water level: column first, else parse "0.4m" from access advisory.
    double? water;
    final rawWater = json['water_level_m'] ?? json['water_level'];
    if (rawWater is num) {
      water = rawWater.toDouble();
    } else if (rawWater is String) {
      water = double.tryParse(rawWater.replaceAll(RegExp(r'[^0-9.]'), ''));
    }
    if (water == null && access.isNotEmpty) {
      final m = RegExp(r'(\d+(?:\.\d+)?)\s*m', caseSensitive: false)
          .firstMatch(access);
      if (m != null) water = double.tryParse(m.group(1)!);
    }

    final rawEvac = json['evacuee_count'] ??
        json['affected_evacuees'] ??
        json['evacuees'];
    final evac = rawEvac is num
        ? rawEvac.toInt()
        : int.tryParse(rawEvac?.toString() ?? '') ?? 0;

    final rawHouseholds = json['affected_households'] ??
        json['household_count'] ??
        json['families'];
    final households = rawHouseholds is num
        ? rawHouseholds.toInt()
        : int.tryParse(rawHouseholds?.toString() ?? '') ?? 0;

    final rawQty = json['quantity_needed'] ?? json['quantity'];
    final qtyNeeded = rawQty is num
        ? rawQty.toDouble()
        : double.tryParse(rawQty?.toString() ?? '') ?? 0;

    return AreaNeed(
      id: json['id']?.toString() ?? '',
      targetArea: (json['target_area'] ??
          json['zone_name'] ??
          json['area'] ??
          '')
          .toString(),
      destinationPps: (json['destination_pps'] ??
          json['shelter_name'] ??
          json['pps_name'] ??
          '')
          .toString(),
      aidType: (json['aid_type'] ??
          json['item_name'] ??
          json['need_type'] ??
          'Supplies')
          .toString(),
      category: (json['category'] ?? json['need_type'] ?? 'General')
          .toString(),
      quantityNeeded: qtyNeeded,
      unit: (json['unit'] ?? 'units').toString(),
      urgency: (json['urgency'] ?? json['severity'] ?? 'Medium').toString(),
      evacueeCount: evac,
      accessAdvisory: access,
      recommendedConvoyRequirements: reqs,
      notes: (json['notes'] ?? json['description'] ?? '').toString(),
      affectedHouseholds: households,
      waterLevelMeters: water,
    );
  }

  AidPledgePrefill toPledgePrefill({String sourceLabel = 'Area Needs'}) {
    return AidPledgePrefill(
      sourceLabel: sourceLabel,
      aidType: aidType,
      category: category,
      quantity: quantityNeeded,
      unit: unit,
      targetArea: targetArea,
      destinationPps: destinationPps,
      deliveryTime: DateTime.now().add(const Duration(hours: 2)),
      convoyRequirements: recommendedConvoyRequirements,
      notes: notes.isNotEmpty
          ? notes
          : 'Fulfilling $urgency priority need for $destinationPps.',
    );
  }
}