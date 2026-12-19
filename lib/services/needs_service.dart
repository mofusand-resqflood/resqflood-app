// ResQFlood | Shelter Manager | Needs
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/aid_pledge.dart';
import '../models/area_need.dart';

class AreaNeedWithProgress {
  final AreaNeed need;
  final double pledgedQuantity;
  final int stockMatchPercent;

  const AreaNeedWithProgress({
    required this.need,
    required this.pledgedQuantity,
    required this.stockMatchPercent,
  });

  double get supplyProgress {
    if (need.quantityNeeded <= 0) return 0;
    return (pledgedQuantity / need.quantityNeeded).clamp(0.0, 1.0);
  }

  int get supplyPercent => (supplyProgress * 100).round();

  double get remainingQuantity {
    final left = need.quantityNeeded - pledgedQuantity;
    return left < 0 ? 0 : left;
  }
}

/// Provides prioritized flood-relief area needs for Shelter Managers.
/// Static sample data (RQF-427) is kept as a local fallback when the
/// privacy view cannot be queried.
class NeedsService {
  const NeedsService();

  static const NeedsService instance = NeedsService();

  /// Personal-data keys that must never be read or rendered.
  static const Set<String> _forbiddenPersonalKeys = {
    'full_name',
    'phone',
    'phone_number',
    'contact_number',
    'email',
    'head_of_household',
    'evacuee_name',
    'resident_name',
    'nric',
    'ic_number',
    'medical_notes',
    'mobility_notes',
  };

  /// Privacy-safe columns expected on the `area_needs` view.
  static const List<String> _safeNeedColumns = [
    'id',
    'shelter_id',
    'target_area',
    'destination_pps',
    'aid_type',
    'category',
    'quantity_needed',
    'unit',
    'urgency',
    'evacuee_count',
    'access_advisory',
    'recommended_convoy_requirements',
    'notes',
    'affected_households',
    'water_level_m',
  ];

  /// Returns true if a row contains no personal data fields.
  static bool isPrivacySafe(Map<String, dynamic> row) {
    return row.keys.every((k) {
      final lower = k.toLowerCase();
      if (_forbiddenPersonalKeys.contains(lower)) return false;
      if (lower.contains('phone')) return false;
      if (lower.contains('full_name')) return false;
      if (lower.contains('nric')) return false;
      if (lower.contains('medical')) return false;
      if (lower.contains('mobility')) return false;
      return true;
    });
  }

  static const AreaNeed topUrgentNeed = AreaNeed(
    id: 'need-shah-alam-water',
    targetArea: 'Shah Alam, Selangor',
    destinationPps: 'SMK Shah Alam Shelter',
    aidType: 'Bottled Water (1.5L)',
    category: 'Food & Water',
    quantityNeeded: 300,
    unit: 'cartons',
    urgency: 'Critical',
    evacueeCount: 420,
    accessAdvisory: '0.4m standing water on access road — 4WD advised',
    recommendedConvoyRequirements: [
      AidPledge.convoy4wdHighClearance,
      AidPledge.convoyWaterproofWrap,
    ],
    notes: 'Urgent clean drinking water replenishment for 420 evacuees.',
  );

  List<AreaNeed> getAreaNeeds() {
    return const [
      topUrgentNeed,
      AreaNeed(
        id: 'need-klang-hygiene',
        targetArea: 'Klang, Selangor',
        destinationPps: 'Dewan Klang',
        aidType: 'Family Hygiene & Sanitary Kits',
        category: 'Hygiene',
        quantityNeeded: 120,
        unit: 'kits',
        urgency: 'High',
        evacueeCount: 280,
        accessAdvisory: 'Heavy rain; waterproof pallet wrapping required',
        recommendedConvoyRequirements: [
          AidPledge.convoyWaterproofWrap,
        ],
        notes: 'Includes soap, toothbrushes, sanitary pads, and wet wipes.',
      ),
      AreaNeed(
        id: 'need-pj-baby',
        targetArea: 'Petaling Jaya, Selangor',
        destinationPps: 'PJ Community Hall',
        aidType: 'Infant Formula & Diapers',
        category: 'Baby & Elderly Care',
        quantityNeeded: 80,
        unit: 'boxes',
        urgency: 'High',
        evacueeCount: 165,
        accessAdvisory: 'Clear main route via Federal Highway',
        recommendedConvoyRequirements: [
          AidPledge.convoyWaterproofWrap,
        ],
        notes: '35 infants and toddlers currently sheltered at hall.',
      ),
      AreaNeed(
        id: 'need-kota-tinggi-bedding',
        targetArea: 'Kota Tinggi, Johor',
        destinationPps: 'Dewan Jubli Intan Kota Tinggi',
        aidType: 'Thermal Blankets & Sleeping Mats',
        category: 'Bedding & Shelter',
        quantityNeeded: 200,
        unit: 'pcs',
        urgency: 'Moderate',
        evacueeCount: 310,
        accessAdvisory:
        'Low-lying bridge approach — high-clearance vehicle needed',
        recommendedConvoyRequirements: [
          AidPledge.convoy4wdHighClearance,
          AidPledge.convoyWaterproofWrap,
        ],
        notes: 'Overnight arrivals expected from Sungai Johor basin.',
      ),
    ];
  }

  /// Fetches aggregated area needs from the `area_needs` privacy view only.
  /// Computes supply progress from aggregated `pledges` and stock match %
  /// from aggregated `stock_items`.
  Future<List<AreaNeedWithProgress>> fetchAreaNeeds() async {
    final client = Supabase.instance.client;

    List<dynamic> rawRows = const [];
    try {
      rawRows = await client
          .from('area_needs')
          .select(_safeNeedColumns.join(', '))
          .order('urgency', ascending: true);
    } catch (_) {
      // View may use different safe column names; select all view columns
      // and filter via privacy guard below.
      try {
        rawRows = await client.from('area_needs').select();
      } catch (_) {
        return _fallbackWithProgress();
      }
    }

    if (rawRows.isEmpty) {
      return _fallbackWithProgress();
    }

    // Aggregated inputs for progress bars (never personal data).
    // Uses the real `pledges` schema: need_id, shelter_id, quantity, status.
    List<dynamic> pledgeRows = const [];
    List<dynamic> stockRows = const [];

    try {
      pledgeRows = await client
          .from('pledges')
          .select('need_id, shelter_id, quantity, status');
    } catch (_) {
      try {
        pledgeRows = await client
            .from('pledges')
            .select('need_id, shelter_id, quantity');
      } catch (_) {}
    }

    try {
      stockRows = await client
          .from('stock_items')
          .select('shelter_id, name, category, quantity');
    } catch (_) {}

    final results = <AreaNeedWithProgress>[];

    for (final raw in rawRows) {
      final row = Map<String, dynamic>.from(raw as Map);
      if (!isPrivacySafe(row)) continue; // never render PII rows

      final need = _parseNeed(row);

      double pledged = _readNum(
        row,
        const ['quantity_pledged', 'pledged_quantity'],
      );
      if (pledged == 0) {
        pledged = _computePledged(need, row, pledgeRows);
      }

      int stockMatch = _readNum(
        row,
        const ['stock_match_percent'],
      ).round();
      if (stockMatch == 0) {
        stockMatch = _computeStockMatch(need, row, stockRows);
      }

      results.add(AreaNeedWithProgress(
        need: need,
        pledgedQuantity: pledged,
        stockMatchPercent: stockMatch.clamp(0, 100),
      ));
    }

    if (results.isEmpty) return _fallbackWithProgress();
    return results;
  }

  List<AreaNeedWithProgress> _fallbackWithProgress() {
    return getAreaNeeds()
        .map(
          (need) => AreaNeedWithProgress(
        need: need,
        pledgedQuantity: 0,
        stockMatchPercent: 0,
      ),
    )
        .toList();
  }

  double _readNum(Map<String, dynamic> row, List<String> keys) {
    for (final k in keys) {
      final v = row[k];
      if (v is num) return v.toDouble();
      if (v is String) {
        final parsed = double.tryParse(v);
        if (parsed != null) return parsed;
      }
    }
    return 0;
  }

  /// Matches pledges by need_id or shelter_id (real schema), with fallback
  /// matching by pps/area/item if those columns exist.
  double _computePledged(
      AreaNeed need,
      Map<String, dynamic> needRow,
      List<dynamic> pledgeRows,
      ) {
    double total = 0;

    final needId = need.id;
    final needShelterId = needRow['shelter_id']?.toString() ?? '';
    final needPps = need.destinationPps.toLowerCase();
    final needArea = need.targetArea.toLowerCase();
    final needType = need.aidType.toLowerCase();
    final needCat = need.category.toLowerCase();

    for (final raw in pledgeRows) {
      final p = Map<String, dynamic>.from(raw as Map);

      final status = (p['status'] ?? '').toString().toLowerCase();
      if (status == 'cancelled' || status == 'rejected') continue;

      final pNeedId = p['need_id']?.toString() ?? '';
      final pShelterId = p['shelter_id']?.toString() ?? '';
      final pPps = (p['destination_pps'] ?? '').toString().toLowerCase();
      final pArea = (p['target_area'] ?? '').toString().toLowerCase();
      final pType = (p['aid_type'] ?? '').toString().toLowerCase();
      final pCat = (p['category'] ?? '').toString().toLowerCase();

      final matchById = pNeedId.isNotEmpty && pNeedId == needId;
      final matchByShelter = pShelterId.isNotEmpty &&
          needShelterId.isNotEmpty &&
          pShelterId == needShelterId;
      final matchPps = pPps.isNotEmpty &&
          (pPps == needPps || pPps == needArea);
      final matchArea = pArea.isNotEmpty &&
          (pArea == needArea || pArea == needPps);
      final matchItem = (pType.isNotEmpty &&
          (pType.contains(needType) || needType.contains(pType))) ||
          (pCat.isNotEmpty && pCat == needCat);

      if (matchById ||
          ((matchByShelter || matchPps || matchArea) && matchItem) ||
          (matchByShelter && pType.isEmpty && pCat.isEmpty)) {
        total += (p['quantity'] as num?)?.toDouble() ?? 0;
      }
    }

    return total;
  }

  int _computeStockMatch(
      AreaNeed need,
      Map<String, dynamic> needRow,
      List<dynamic> stockRows,
      ) {
    if (need.quantityNeeded <= 0) return 0;

    double stockQty = 0;
    final needShelterId = needRow['shelter_id']?.toString() ?? '';
    final needType = need.aidType.toLowerCase();
    final needCat = need.category.toLowerCase();

    for (final raw in stockRows) {
      final s = Map<String, dynamic>.from(raw as Map);

      final sShelterId = s['shelter_id']?.toString() ?? '';
      if (needShelterId.isNotEmpty &&
          sShelterId.isNotEmpty &&
          sShelterId != needShelterId) {
        continue;
      }

      final sName = (s['name'] ?? '').toString().toLowerCase();
      final sCat = (s['category'] ?? '').toString().toLowerCase();

      final matches = (sName.isNotEmpty &&
          (sName.contains(needType) || needType.contains(sName))) ||
          (sCat.isNotEmpty && sCat == needCat);

      if (matches) {
        stockQty += (s['quantity'] as num?)?.toDouble() ?? 0;
      }
    }

    return ((stockQty / need.quantityNeeded) * 100).clamp(0, 100).round();
  }

  AreaNeed _parseNeed(Map<String, dynamic> row) {
    final reqRaw = row['recommended_convoy_requirements'];
    final reqs = reqRaw is List
        ? reqRaw.map((e) => e.toString()).toList()
        : const <String>[];

    final rawQty = row['quantity_needed'];
    final qtyNeeded = rawQty is num
        ? rawQty.toDouble()
        : double.tryParse(rawQty?.toString() ?? '') ?? 0;

    return AreaNeed(
      id: row['id']?.toString() ?? '',
      targetArea: (row['target_area'] ?? '').toString(),
      destinationPps: (row['destination_pps'] ?? '').toString(),
      aidType: (row['aid_type'] ?? 'Supplies').toString(),
      category: (row['category'] ?? 'General').toString(),
      quantityNeeded: qtyNeeded,
      unit: (row['unit'] ?? 'units').toString(),
      urgency: (row['urgency'] ?? 'Medium').toString(),
      evacueeCount: (row['evacuee_count'] as num?)?.toInt() ?? 0,
      accessAdvisory: (row['access_advisory'] ?? '').toString(),
      recommendedConvoyRequirements: reqs,
      notes: (row['notes'] ?? '').toString(),
    );
  }
}