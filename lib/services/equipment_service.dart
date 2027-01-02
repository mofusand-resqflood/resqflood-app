// ResQFlood | First Responder | Teams: Inventory read and update
//
// RQF-380: team leads and dispatchers see the equipment of every unit and
// can change quantity and availability. The database (RLS) has the final say
// on who may update; this service also checks the role first so the screen
// can show a clear message.
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../models/equipment_item.dart';
import '../models/rescue_case.dart';
 
typedef EquipmentStreamLoader = Stream<List<EquipmentItem>> Function();
typedef RoleReader = Future<String?> Function();
typedef EquipmentWriter =
    Future<List<Map<String, dynamic>>> Function(
      String equipmentId,
      Map<String, dynamic> values,
    );
 
class EquipmentService {
  EquipmentService({
    EquipmentStreamLoader? streamLoader,
    RoleReader? roleReader,
    EquipmentWriter? writer,
  }) : _streamLoader = streamLoader,
       _roleReader = roleReader,
       _writer = writer;
 
  final EquipmentStreamLoader? _streamLoader;
  final RoleReader? _roleReader;
  final EquipmentWriter? _writer;
 
  /// Streams equipment joined with team names for grouping by unit.
  Stream<List<EquipmentItem>> watchEquipment() {
    final loader = _streamLoader;
    if (loader != null) return loader();
 
    // Supabase may not be started (for example in widget tests). Give the
    // screen an error to show instead of crashing the build.
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Stream<List<EquipmentItem>>.error(
        Exception('Equipment is not available right now.'),
      );
    }
 
    return client
        .from('equipment')
        .stream(primaryKey: ['id'])
        .order('name', ascending: true)
        .asyncMap((rows) async {
          final teams = await client.from('teams').select('id, name');
 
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
 
  Future<String?> _currentRole() async {
    final reader = _roleReader;
    if (reader != null) return reader();
 
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) return null;
    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', userId)
        .maybeSingle();
    return profile?['role']?.toString();
  }
 
  /// Updates quantity and availability.
  ///
  /// RLS can silently match zero rows (for example a team lead editing
  /// another unit), so the update asks for the row back and fails loudly
  /// when nothing changed.
  Future<void> updateEquipment({
    required String equipmentId,
    required int quantity,
    required bool isAvailable,
  }) async {
    final role = await _currentRole();
    if (role == null) {
      throw Exception('You must be signed in.');
    }
    if (role != 'team_lead' && role != 'dispatcher') {
      throw Exception('Only team leads can update equipment inventory.');
    }
    if (quantity < 0) {
      throw Exception('Quantity cannot be negative.');
    }
 
    final values = <String, dynamic>{
      'quantity': quantity,
      'is_available': isAvailable,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
 
    final writer = _writer;
    final List<Map<String, dynamic>> changed;
    if (writer != null) {
      changed = await writer(equipmentId, values);
    } else {
      final rows = await Supabase.instance.client
          .from('equipment')
          .update(values)
          .eq('id', equipmentId)
          .select('id');
      changed = [for (final row in rows) Map<String, dynamic>.from(row)];
    }
 
    if (changed.isEmpty) {
      throw Exception('You can only update the equipment of your own unit.');
    }
  }
 
  /// RQF-390: 4 passed is ready, 2 or 3 is low readiness, fewer is unready.
  static String computeReadinessStatus({
    required bool fuelBatteryOk,
    required bool lifeJacketsOk,
    required bool firstAidOk,
    required bool commsOk,
  }) {
    final passed = [
      fuelBatteryOk,
      lifeJacketsOk,
      firstAidOk,
      commsOk,
    ].where((ok) => ok).length;
    if (passed == 4) return 'ready';
    if (passed >= 2) return 'low_readiness';
    return 'unready';
  }

  /// RQF-390: saves the pre-shift check with its time and status.
  ///
  /// A failed check also marks the item unavailable, so dispatch and the AI
  /// suggestions (which read `is_available`) do not offer it. Passing again
  /// makes it available only when a failed check had blocked it, so an item
  /// that is away for maintenance stays unavailable.
  Future<void> submitReadinessChecklist({
    required EquipmentItem item,
    required bool fuelBatteryOk,
    required bool lifeJacketsOk,
    required bool firstAidOk,
    required bool commsOk,
    String notes = '',
  }) async {
    final role = await _currentRole();
    if (role != 'team_lead' && role != 'dispatcher') {
      throw Exception('Only team leads can complete the readiness checklist.');
    }

    final status = computeReadinessStatus(
      fuelBatteryOk: fuelBatteryOk,
      lifeJacketsOk: lifeJacketsOk,
      firstAidOk: firstAidOk,
      commsOk: commsOk,
    );
    final now = DateTime.now().toUtc().toIso8601String();
    final note = notes.trim();

    final values = <String, dynamic>{
      'fuel_battery_ok': fuelBatteryOk,
      'life_jackets_ok': lifeJacketsOk,
      'first_aid_ok': firstAidOk,
      'comms_ok': commsOk,
      'readiness_status': status,
      'last_readiness_check_at': now,
      'readiness_notes': note.isEmpty ? null : note,
      'updated_at': now,
      if (status != 'ready')
        'is_available': false
      else if (item.failedReadinessCheck)
        'is_available': true,
    };

    final writer = _writer;
    final List<Map<String, dynamic>> changed;
    if (writer != null) {
      changed = await writer(item.id, values);
    } else {
      final rows = await Supabase.instance.client
          .from('equipment')
          .update(values)
          .eq('id', item.id)
          .select('id');
      changed = [for (final row in rows) Map<String, dynamic>.from(row)];
    }

    if (changed.isEmpty) {
      throw Exception('You can only update the equipment of your own unit.');
    }
  }

  /// Which equipment categories a case needs, read from its title and
  /// description. Water and trapped cases need a boat and life jackets,
  /// medical cases need a medical kit, everything else needs a 4WD truck.
  static List<String> requiredCategories(String title, [String? description]) {
    final text = '$title ${description ?? ''}'.toLowerCase();
    final required = <String>[];
    if (text.contains('water') ||
        text.contains('flood') ||
        text.contains('roof') ||
        text.contains('trapped')) {
      required
        ..add('boat')
        ..add('life_jackets');
    }
    if (text.contains('medical') || text.contains('injured')) {
      required.add('medical_kit');
    }
    if (required.isEmpty) {
      required.add('4wd_truck');
    }
    return required;
  }
 
  /// Picks the team that has the most ready gear for the case.
  /// Only teams in [availableTeamIds] count, so the suggestion is never a
  /// team that cannot be assigned. Returns null when no team qualifies.
  static String? pickTeam({
    required List<EquipmentItem> items,
    required List<String> required,
    required Set<String> availableTeamIds,
  }) {
    final scores = <String, int>{};
    for (final item in items) {
      if (!item.isReadyForDeployment) continue;
      if (!required.contains(item.category)) continue;
      if (!availableTeamIds.contains(item.teamId)) continue;
      scores[item.teamId] = (scores[item.teamId] ?? 0) + item.quantity;
    }
    if (scores.isEmpty) return null;
 
    final ids = scores.keys.toList()..sort();
    var best = ids.first;
    for (final id in ids) {
      if (scores[id]! > scores[best]!) best = id;
    }
    return best;
  }
 
  /// AI suggestion connected to equipment: only ready gear counts
  /// (available and quantity above zero).
  Future<String?> suggestTeamForCase(
    RescueCase rescueCase, {
    required Set<String> availableTeamIds,
  }) async {
    final items = await watchEquipment().first;
    return pickTeam(
      items: items,
      required: requiredCategories(rescueCase.title, rescueCase.description),
      availableTeamIds: availableTeamIds,
    );
  }
 
  /// Summary counts of ready equipment by category.
  Future<Map<String, int>> availableEquipmentCounts() async {
    final items = await watchEquipment().first;
    final counts = <String, int>{};
    for (final item in items) {
      if (item.isReadyForDeployment) {
        counts[item.category] = (counts[item.category] ?? 0) + item.quantity;
      }
    }
    return counts;
  }
}
 