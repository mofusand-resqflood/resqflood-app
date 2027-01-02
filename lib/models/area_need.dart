// ResQFlood | Shelter Manager | Needs
import 'aid_pledge.dart';

double _toDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}') ?? 0;
}

double? _toDoubleOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

int _toInt(Object? value) => _toDouble(value).round();

/// One supply bar on an area card: how much is needed and how much is
/// supplied (current stock plus open pledges) for one category (RQF-414).
class SupplyProgress {
  const SupplyProgress({
    required this.category,
    required this.needed,
    required this.supplied,
  });

  /// Same names as [AidPledge.categories], so it can pre-fill the pledge form.
  final String category;
  final double needed;
  final double supplied;

  bool get hasNeed => needed > 0;

  /// 0.0 to 1.0, or null when no need is reported for this category.
  double? get ratio =>
      hasNeed ? (supplied / needed).clamp(0.0, 1.0).toDouble() : null;

  int? get percent => ratio == null ? null : (ratio! * 100).round();
}

/// Aggregated flood-relief need for one area. It is built only from the
/// `area_need_summary` privacy view: counts, totals and labels. It has no
/// field for a name, phone number or household code (RQF-414).
class AreaNeed {
  const AreaNeed({
    required this.id,
    required this.targetArea,
    required this.destinationPps,
    this.zone,
    this.severity = 'unknown',
    this.evacueeCount = 0,
    this.householdCount = 0,
    this.waterLevelM,
    this.roadAccess = 'clear',
    this.blockedRoadCount = 0,
    this.supply = const [],
    this.stockMatchPct,
    this.shelterStatus = 'open',
    this.waterNeeded = 0,
    this.infantCount = 0,
  });

  /// The shelter id of the area.
  final String id;
  final String targetArea;
  final String destinationPps;
  final String? zone;

  /// critical, high, moderate, low or unknown.
  final String severity;
  final int evacueeCount;
  final int householdCount;

  /// Highest recent water depth near the area in metres, or null.
  final double? waterLevelM;

  /// clear, limited or blocked.
  final String roadAccess;
  final int blockedRoadCount;
  final List<SupplyProgress> supply;

  /// Share of the needs that current stock covers, 0 to 100, or null.
  final int? stockMatchPct;

  /// RQF-431: open, nearly_full or full.
  final String shelterStatus;

  /// RQF-415: totals behind the Potable Water and Infant Nutrition chips.
  final int waterNeeded;
  final int infantCount;

  /// RQF-431: the words for the map pin, or null when there is room.
  String? get fullnessLabel => switch (shelterStatus) {
    'nearly_full' => 'Nearly Full',
    'full' => 'Full',
    _ => null,
  };

  /// Reads one row of the privacy view. Unknown keys are ignored.
  factory AreaNeed.fromRow(Map<String, dynamic> row) {
    return AreaNeed(
      id: '${row['shelter_id']}',
      targetArea: '${row['target_area'] ?? ''}',
      destinationPps: '${row['destination_pps'] ?? ''}',
      zone: row['zone'] == null ? null : '${row['zone']}',
      severity: '${row['severity'] ?? 'unknown'}'.toLowerCase(),
      evacueeCount: _toInt(row['evacuee_count']),
      householdCount: _toInt(row['household_count']),
      waterLevelM: _toDoubleOrNull(row['water_level_m']),
      roadAccess: '${row['road_access'] ?? 'clear'}'.toLowerCase(),
      blockedRoadCount: _toInt(row['blocked_road_count']),
      supply: [
        SupplyProgress(
          category: 'Food & Water',
          needed: _toDouble(row['need_food_water']),
          supplied: _toDouble(row['supplied_food_water']),
        ),
        SupplyProgress(
          category: 'Medical',
          needed: _toDouble(row['need_medical']),
          supplied: _toDouble(row['supplied_medical']),
        ),
        SupplyProgress(
          category: 'Bedding & Shelter',
          needed: _toDouble(row['need_bedding']),
          supplied: _toDouble(row['supplied_bedding']),
        ),
      ],
      stockMatchPct:
          row['stock_match_pct'] == null ? null : _toInt(row['stock_match_pct']),
      shelterStatus: '${row['shelter_status'] ?? 'open'}',
      waterNeeded: _toInt(row['need_water']),
      infantCount: _toInt(row['infant_count']),
    );
  }

  String get severityLabel => severity.isEmpty
      ? 'Unknown'
      : '${severity[0].toUpperCase()}${severity.substring(1)}';

  int get severityRank {
    switch (severity) {
      case 'critical':
        return 4;
      case 'high':
        return 3;
      case 'moderate':
        return 2;
      case 'low':
        return 1;
      default:
        return 0;
    }
  }

  /// The category with the lowest supply share, or null if nothing is needed.
  String? get mostUnmetCategory {
    SupplyProgress? worst;
    for (final item in supply) {
      if (!item.hasNeed) continue;
      if (worst == null || item.ratio! < worst.ratio!) worst = item;
    }
    return worst?.category;
  }

  /// Opens the pledge form with the area already selected.
  AidPledgePrefill toPledgePrefill({String sourceLabel = 'Area Needs'}) {
    final convoy = <String>[
      if (roadAccess != 'clear') AidPledge.convoy4wdHighClearance,
      if (waterLevelM != null && waterLevelM! >= 0.3)
        AidPledge.convoyWaterproofWrap,
    ];
    return AidPledgePrefill(
      sourceLabel: sourceLabel,
      category: mostUnmetCategory,
      targetArea: targetArea,
      destinationPps: destinationPps,
      deliveryTime: DateTime.now().add(const Duration(hours: 2)),
      convoyRequirements: convoy,
      notes: 'Offering help for $destinationPps ($severityLabel need).',
    );
  }
}
