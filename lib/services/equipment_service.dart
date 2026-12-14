import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/equipment_item.dart';
import '../models/rescue_case.dart';

class EquipmentService {
  /// Streams equipment joined with team names for grouping by unit.
  Stream<List<EquipmentItem>> watchEquipment() {
    return Supabase.instance.client
        .from('equipment')
        .stream(primaryKey: ['id'])
        .order('name', ascending: true)
        .asyncMap((rows) async {
      final teams = await Supabase.instance.client
          .from('teams')
          .select('id, name');

      final teamMap = {
        for (final t in teams)
          t['id'].toString(): t['name']?.toString() ?? 'Unit',
      };

      return rows.map((row) {
        final merged = Map<String, dynamic>.from(row);
        merged['team_name'] =
            teamMap[row['team_id']?.toString()] ?? 'Unassigned Unit';
        return EquipmentItem.fromJson(merged);
      }).toList();
    });
  }

  /// RLS-safe update with explicit team lead check.
  Future<void> updateEquipment({
    required String equipmentId,
    required int quantity,
    required bool isAvailable,
  }) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;

    if (userId == null) {
      throw Exception('You must be signed in.');
    }

    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', userId)
        .maybeSingle();

    final role = profile?['role'];
    if (role != 'team_lead' && role != 'dispatcher') {
      throw Exception('Only team leads can update equipment inventory.');
    }

    if (quantity < 0) {
      throw Exception('Quantity cannot be negative.');
    }

    await client.from('equipment').update({
      'quantity': quantity,
      'is_available': isAvailable,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', equipmentId);
  }

  /// AI suggestion: picks a team with available gear required for this case.
  Future<String?> suggestTeamForCase(RescueCase rescueCase) async {
    final items = await watchEquipment().first;
    final title = rescueCase.title.toLowerCase();

    final List<String> requiredCategories = [];
    if (title.contains('water') ||
        title.contains('flood') ||
        title.contains('roof') ||
        title.contains('trapped')) {
      requiredCategories.add('boat');
      requiredCategories.add('life_jackets');
    }
    if (title.contains('medical') || title.contains('injured')) {
      requiredCategories.add('medical_kit');
    }
    if (requiredCategories.isEmpty) {
      requiredCategories.add('4wd_truck');
    }

    // Score each team by how many required available items it has
    final Map<String, int> teamScores = {};
    for (final item in items) {
      if (!item.isReadyForDeployment) continue; // is_available && quantity > 0
      if (!requiredCategories.contains(item.category)) continue;

      teamScores[item.teamId] = (teamScores[item.teamId] ?? 0) + item.quantity;
    }

    if (teamScores.isEmpty) return null;

    final best = teamScores.entries.reduce(
          (a, b) => a.value >= b.value ? a : b,
    );
    return best.key;
  }

  /// Summary counts of available equipment by category.
  Future<Map<String, int>> availableEquipmentCounts() async {
    final items = await watchEquipment().first;
    final counts = <String, int>{};

    for (final item in items) {
      if (item.isReadyForDeployment) {
        counts[item.category] =
            (counts[item.category] ?? 0) + item.quantity;
      }
    }
    return counts;
  }
}