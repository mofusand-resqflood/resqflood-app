// ResQFlood | Shelter Manager | Home (RQF-411)
import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/aid_pledge.dart';

/// A single relief item needed in a sector.
class SectorNeedItem {
  const SectorNeedItem({
    required this.name,
    required this.unmetQuantity,
    required this.unit,
    required this.availableStock,
  });

  final String name;
  final int unmetQuantity;
  final String unit;
  final int availableStock;

  Map<String, dynamic> toJson() => {
    'name': name,
    'unmetQuantity': unmetQuantity,
    'unit': unit,
    'availableStock': availableStock,
  };

  factory SectorNeedItem.fromJson(Map<String, dynamic> json) {
    return SectorNeedItem(
      name: (json['name'] as String?)?.trim() ?? 'Aid item',
      unmetQuantity: (json['unmetQuantity'] as num?)?.toInt() ?? 0,
      unit: (json['unit'] as String?)?.trim() ?? 'units',
      availableStock: (json['availableStock'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Aggregated unmet needs and severity for one field sector.
class SectorNeed {
  const SectorNeed({
    required this.area,
    required this.severity,
    required this.items,
  });

  final String area;

  /// 1 (low) to 5 (critical).
  final int severity;
  final List<SectorNeedItem> items;

  int get unmetTotal =>
      items.fold<int>(0, (sum, item) => sum + math.max(0, item.unmetQuantity));

  int get stockMatchPercent {
    final total = unmetTotal;
    if (total <= 0) return 0;
    final covered = items.fold<int>(
      0,
      (sum, item) =>
          sum +
          math.min(
            math.max(0, item.availableStock),
            math.max(0, item.unmetQuantity),
          ),
    );
    return math.min(100, ((covered / total) * 100).round());
  }

  double get score =>
      ((severity * 20) +
      (math.min(unmetTotal, 100) * 0.5) +
      (stockMatchPercent * 0.5));

  Map<String, dynamic> toJson() => {
    'area': area,
    'severity': severity,
    'items': items.map((e) => e.toJson()).toList(),
  };
}

/// Output shown on `TopNeedCard` (either from Edge Function AI or fallback).
class TopNeedRecommendation {
  const TopNeedRecommendation({
    required this.area,
    required this.severity,
    required this.unmetTotal,
    required this.stockMatchPercent,
    required this.score,
    required this.items,
    required this.usedFallback,
    required this.reason,
  });

  final String area;
  final int severity;
  final int unmetTotal;
  final int stockMatchPercent;
  final double score;
  final List<SectorNeedItem> items;
  final bool usedFallback;
  final String reason;

  /// Formatted item summary ready to pre-fill the pledge form.
  String get pledgeItemsSummary =>
      items.map((i) => '${i.name} (${i.unmetQuantity} ${i.unit})').join(', ');

  /// Values for the pledge form: the area and the first (most urgent) item
  /// as the aid type, with every item listed in the notes (RQF-411).
  AidPledgePrefill toPledgePrefill({String sourceLabel = 'Home Top Need'}) {
    final first = items.isNotEmpty ? items.first : null;
    return AidPledgePrefill(
      sourceLabel: sourceLabel,
      aidType: first?.name,
      category: first == null ? null : _categoryFor(first.name),
      quantity: first != null && first.unmetQuantity > 0
          ? first.unmetQuantity.toDouble()
          : null,
      unit: first?.unit,
      targetArea: area,
      deliveryTime: DateTime.now().add(const Duration(hours: 2)),
      notes: 'Top need in $area: $pledgeItemsSummary. $reason',
    );
  }

  static String _categoryFor(String itemName) {
    final n = itemName.toLowerCase();
    if (n.contains('infant') || n.contains('baby') || n.contains('elder')) {
      return 'Baby & Elderly Care';
    }
    if (n.contains('water') ||
        n.contains('rice') ||
        n.contains('food') ||
        n.contains('meal')) {
      return 'Food & Water';
    }
    if (n.contains('hygiene') || n.contains('sanitary')) return 'Hygiene';
    if (n.contains('bedding') ||
        n.contains('blanket') ||
        n.contains('mattress') ||
        n.contains('tent')) {
      return 'Bedding & Shelter';
    }
    if (n.contains('medic') || n.contains('first aid')) return 'Medical';
    return AidPledge.defaultCategory;
  }

  factory TopNeedRecommendation.fromSector(
    SectorNeed sector, {
    required bool usedFallback,
  }) {
    final unmet = sector.unmetTotal;
    final match = sector.stockMatchPercent;
    return TopNeedRecommendation(
      area: sector.area,
      severity: sector.severity,
      unmetTotal: unmet,
      stockMatchPercent: match,
      score: sector.score,
      items: sector.items,
      usedFallback: usedFallback,
      reason: usedFallback
          ? 'Rule-based fallback: largest unmet need ($unmet units)'
          : 'Severity ${sector.severity}/5 · $unmet unmet units · $match% stock match',
    );
  }

  factory TopNeedRecommendation.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(SectorNeedItem.fromJson)
              .toList()
        : <SectorNeedItem>[];
    return TopNeedRecommendation(
      area: (json['area'] as String?)?.trim() ?? 'Unknown Area',
      severity: (json['severity'] as num?)?.toInt() ?? 1,
      unmetTotal: (json['unmetTotal'] as num?)?.toInt() ?? 0,
      stockMatchPercent: (json['stockMatchPercent'] as num?)?.toInt() ?? 0,
      score: (json['score'] as num?)?.toDouble() ?? 0,
      items: items,
      usedFallback: json['usedFallback'] as bool? ?? false,
      reason: (json['reason'] as String?)?.trim() ?? '',
    );
  }
}

/// 5 sample sectors for local development and unit tests (RQF-411).
const List<SectorNeed> kSampleSectors = [
  SectorNeed(
    area: 'Sector 1',
    severity: 2,
    items: [
      SectorNeedItem(
        name: 'Blankets',
        unmetQuantity: 40,
        unit: 'pcs',
        availableStock: 25,
      ),
    ],
  ),
  SectorNeed(
    area: 'Sector 2',
    severity: 3,
    items: [
      SectorNeedItem(
        name: 'Rice Packs',
        unmetQuantity: 60,
        unit: 'kg',
        availableStock: 40,
      ),
    ],
  ),
  SectorNeed(
    area: 'Sector 3',
    severity: 4,
    items: [
      SectorNeedItem(
        name: 'Hygiene Kits',
        unmetQuantity: 55,
        unit: 'kits',
        availableStock: 20,
      ),
    ],
  ),
  SectorNeed(
    area: 'Sector 4',
    severity: 5,
    items: [
      SectorNeedItem(
        name: 'Drinking Water',
        unmetQuantity: 120,
        unit: 'bottles',
        availableStock: 100,
      ),
      SectorNeedItem(
        name: 'Infant Nutrition',
        unmetQuantity: 45,
        unit: 'packs',
        availableStock: 35,
      ),
    ],
  ),
  SectorNeed(
    area: 'Sector 5',
    severity: 3,
    items: [
      SectorNeedItem(
        name: 'Flashlights',
        unmetQuantity: 30,
        unit: 'pcs',
        availableStock: 30,
      ),
    ],
  ),
];

/// RQF-411: Calls the `dispatch_match` Edge Function and falls back to a
/// simple rule-based selection (largest unmet need) if the AI call fails.
class DispatchMatchService {
  const DispatchMatchService({this.invoker});

  /// Optional test hook to override the Supabase Edge Function call.
  final Future<dynamic> Function(List<SectorNeed> sectors)? invoker;

  /// Rule-based fallback: picks the sector with the largest total unmet need
  /// (tie-broken by highest severity).
  static TopNeedRecommendation computeRuleBasedTopNeed(
    List<SectorNeed> sectors,
  ) {
    final sorted = List<SectorNeed>.from(sectors)
      ..sort((a, b) {
        final byUnmet = b.unmetTotal.compareTo(a.unmetTotal);
        if (byUnmet != 0) return byUnmet;
        return b.severity.compareTo(a.severity);
      });
    return TopNeedRecommendation.fromSector(sorted.first, usedFallback: true);
  }

  /// Scored AI recommendation (highest weighted score).
  static TopNeedRecommendation computeScoredTopNeed(List<SectorNeed> sectors) {
    final sorted = List<SectorNeed>.from(sectors)
      ..sort((a, b) => b.score.compareTo(a.score));
    return TopNeedRecommendation.fromSector(sorted.first, usedFallback: false);
  }

  Future<TopNeedRecommendation> getTopNeed({
    List<SectorNeed> sectors = kSampleSectors,
  }) async {
    try {
      Map<String, dynamic>? data;
      if (invoker != null) {
        data = await invoker!(sectors);
      } else {
        final response = await Supabase.instance.client.functions.invoke(
          'dispatch_match',
          body: {'sectors': sectors.map((s) => s.toJson()).toList()},
        );
        if (response.data is Map<String, dynamic>) {
          data = response.data as Map<String, dynamic>;
        }
      }
      if (data != null && data['area'] != null) {
        return TopNeedRecommendation.fromJson(data);
      }
    } catch (_) {
      // Fall through to rule-based fallback below.
    }
    return computeRuleBasedTopNeed(sectors);
  }
}
