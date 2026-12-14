// ResQFlood | First Responder | Requests: AI dispatch & equipment recommendation (RQF-372)
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/rescue_case.dart';
import '../models/team.dart';

typedef JsonMap = Map<String, dynamic>;

class DispatchRecommendation {
  final String? recommendedTeamId;
  final String recommendedTeamName;
  final String recommendedTeamZone;
  final String equipmentType; // 'Fibre Rescue Boat' | '4WD Truck'
  final bool equipmentAvailable;
  final int availableQuantity;
  final String reason;
  final bool isAiGenerated;

  const DispatchRecommendation({
    required this.recommendedTeamId,
    required this.recommendedTeamName,
    required this.recommendedTeamZone,
    required this.equipmentType,
    required this.equipmentAvailable,
    required this.availableQuantity,
    required this.reason,
    required this.isAiGenerated,
  });

  factory DispatchRecommendation.fromJson(JsonMap json) {
    return DispatchRecommendation(
      recommendedTeamId: json['recommended_team_id']?.toString(),
      recommendedTeamName:
      json['recommended_team_name']?.toString() ?? 'Next Available Unit',
      recommendedTeamZone:
      json['recommended_team_zone']?.toString() ?? 'Assigned Zone',
      equipmentType: json['equipment_type']?.toString() ?? '4WD Truck',
      equipmentAvailable: json['equipment_available'] == true,
      availableQuantity: (json['available_quantity'] as num?)?.toInt() ?? 0,
      reason: json['reason']?.toString() ?? '',
      isAiGenerated: json['source']?.toString() == 'ai',
    );
  }
}

class DispatchService {
  /// Fetches an AI + inventory-backed team & equipment suggestion from
  /// `recommend_dispatch`, falling back smoothly to local deterministic rules
  /// if offline or if the Edge Function has not been deployed yet.
  Future<DispatchRecommendation> getRecommendation({
    required RescueCase rescueCase,
    List<Team> availableTeams = const [],
  }) async {
    try {
      final client = Supabase.instance.client;

      // Read current inventory from `equipment_items` (fallback to `equipment`)
      final List<JsonMap> equipmentRows = [];
      try {
        final res = await client
            .from('equipment_items')
            .select('id, station_id, zone, team_id, name, quantity, status');
        for (final item in res) {
          equipmentRows.add(JsonMap.from(item));
        }
      } catch (_) {
        try {
          final legacyRes = await client
              .from('equipment')
              .select('id, team_id, name, quantity, status');
          for (final item in legacyRes) {
            equipmentRows.add(JsonMap.from(item));
          }
        } catch (_) {
          // Proceed with empty inventory list if offline
        }
      }

      final teamsPayload = availableTeams
          .map((t) => {
        'id': t.id,
        'name': t.name,
        'zone_name': t.zoneName,
        'status': t.status,
      })
          .toList();

      final response = await client.functions.invoke(
        'recommend_dispatch',
        body: {
          'case_id': rescueCase.id,
          'case_ref': rescueCase.caseRef,
          'title': rescueCase.title,
          'priority': rescueCase.priority,
          'headcount': rescueCase.headcount,
          'ai_depth_min': rescueCase.aiDepthMinMeters,
          'ai_depth_max': rescueCase.aiDepthMaxMeters,
          'water_depth_category': rescueCase.waterDepthCategory,
          'vulnerable_tags': rescueCase.vulnerableTags,
          if (teamsPayload.isNotEmpty) 'teams': teamsPayload,
          if (equipmentRows.isNotEmpty) 'equipment_items': equipmentRows,
        },
      );

      final data = response.data;
      if (data is JsonMap && data['equipment_type'] != null) {
        return DispatchRecommendation.fromJson(data);
      }
      return buildLocalFallback(
        rescueCase: rescueCase,
        availableTeams: availableTeams,
        equipmentItems: equipmentRows,
      );
    } catch (_) {
      return buildLocalFallback(
        rescueCase: rescueCase,
        availableTeams: availableTeams,
      );
    }
  }

  /// Simple deterministic rule fallback (depth + headcount + available equipment).
  DispatchRecommendation buildLocalFallback({
    required RescueCase rescueCase,
    List<Team> availableTeams = const [],
    List<JsonMap> equipmentItems = const [],
  }) {
    final effectiveDepth = _resolveEffectiveDepth(rescueCase);
    final headcount = rescueCase.headcount < 1 ? 1 : rescueCase.headcount;

    int boatQty = 0;
    int truckQty = 0;
    final Map<String, Set<String>> teamEquipment = {};

    for (final item in equipmentItems) {
      final status = (item['status'] ?? '').toString().toLowerCase();
      final isReady = status == 'available' || status == 'operational';
      final qty = (item['quantity'] as num?)?.toInt() ?? 0;
      if (!isReady || qty <= 0) continue;

      final lowerName = (item['name'] ?? '').toString().toLowerCase();
      String? eqType;
      if (lowerName.contains('boat') || lowerName.contains('bot')) {
        eqType = 'Fibre Rescue Boat';
        boatQty += qty;
      } else if (lowerName.contains('4wd') ||
          lowerName.contains('4x4') ||
          lowerName.contains('truck') ||
          lowerName.contains('trak')) {
        eqType = '4WD Truck';
        truckQty += qty;
      }

      final tid = item['team_id']?.toString();
      if (eqType != null && tid != null && tid.isNotEmpty) {
        teamEquipment.putIfAbsent(tid, () => {}).add(eqType);
      }
    }

    final needsBoat = effectiveDepth != null && effectiveDepth >= 0.8;
    final preferred = needsBoat ? 'Fibre Rescue Boat' : '4WD Truck';
    String chosen = preferred;
    int availableQty = preferred == 'Fibre Rescue Boat' ? boatQty : truckQty;
    bool switched = false;

    if (equipmentItems.isNotEmpty && availableQty <= 0) {
      final alt = preferred == 'Fibre Rescue Boat'
          ? '4WD Truck'
          : 'Fibre Rescue Boat';
      final altQty = alt == 'Fibre Rescue Boat' ? boatQty : truckQty;
      if (altQty > 0) {
        chosen = alt;
        availableQty = altQty;
        switched = true;
      }
    }

    Team? selectedTeam;
    if (availableTeams.isNotEmpty) {
      final sorted = [...availableTeams];
      sorted.sort((a, b) {
        int score(Team t) {
          var s = t.status.toLowerCase() == 'available' ? 10 : 0;
          if (teamEquipment[t.id]?.contains(chosen) ?? false) s += 8;
          final n = t.name.toLowerCase();
          if (chosen == 'Fibre Rescue Boat' && n.contains('boat')) s += 5;
          if (chosen == '4WD Truck' &&
              (n.contains('land') ||
                  n.contains('4wd') ||
                  n.contains('rescue'))) {
            s += 4;
          }
          return s;
        }

        return score(b).compareTo(score(a));
      });
      selectedTeam = sorted.first;
    }

    final List<String> reasons = [];
    if (effectiveDepth != null) {
      reasons.add(
        needsBoat
            ? 'Water depth is ${effectiveDepth.toStringAsFixed(1)}m (>= 0.8m), requiring boat deployment.'
            : 'Water depth is ${effectiveDepth.toStringAsFixed(1)}m (< 0.8m), suitable for 4WD vehicle access.',
      );
    } else {
      reasons.add(
        'Water depth not measured; defaulting to 4WD Truck for versatile road access.',
      );
    }

    if (switched) {
      reasons.add(
        '$preferred is unavailable in inventory; recommending $chosen ($availableQty available).',
      );
    } else if (equipmentItems.isNotEmpty) {
      reasons.add(
        availableQty > 0
            ? '$chosen available ($availableQty in stock).'
            : 'No $chosen currently available in inventory—confirm depot readiness.',
      );
    }

    reasons.add(
      headcount >= 5
          ? 'Headcount of $headcount people may require extra life vests or multiple trips.'
          : 'Sized for $headcount ${headcount == 1 ? 'person' : 'people'}.',
    );

    if (rescueCase.vulnerableTags.isNotEmpty) {
      reasons.add(
          'Vulnerable groups: ${rescueCase.vulnerableTags.join(', ')}.');
    }

    return DispatchRecommendation(
      recommendedTeamId: selectedTeam?.id,
      recommendedTeamName: selectedTeam?.name ??
          (chosen == 'Fibre Rescue Boat'
              ? 'Water Rescue Unit'
              : '4WD Land Unit'),
      recommendedTeamZone: selectedTeam?.zoneName ?? 'Active Sector',
      equipmentType: chosen,
      equipmentAvailable: equipmentItems.isEmpty ? true : availableQty > 0,
      availableQuantity: availableQty,
      reason: reasons.join(' '),
      isAiGenerated: false,
    );
  }

  double? _resolveEffectiveDepth(RescueCase rescueCase) {
    if (rescueCase.aiDepthMaxMeters != null) return rescueCase.aiDepthMaxMeters;
    if (rescueCase.aiDepthMinMeters != null) return rescueCase.aiDepthMinMeters;
    final cat = (rescueCase.waterDepthCategory ?? '').toLowerCase().trim();
    if (cat.isEmpty) return null;
    if (cat.contains('roof') || cat.contains('chest') || cat.contains('deep')) {
      return 1.5;
    }
    if (cat.contains('waist')) return 1.0;
    if (cat.contains('knee') || cat.contains('moderate')) return 0.5;
    if (cat.contains('ankle') || cat.contains('shallow')) return 0.2;
    return null;
  }
}