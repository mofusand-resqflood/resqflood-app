// ResQFlood | Shelter Manager | Needs
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/area_need.dart';

/// Loads the rows of the privacy view. [columns] is the comma list to select.
/// Tests pass a fake loader. The app reads the real view.
typedef AreaNeedRowLoader = Future<List<Map<String, dynamic>>> Function(
  String columns,
);

/// Reads area needs for Shelter Managers (RQF-414).
///
/// It reads only the `area_need_summary` view and only the columns listed in
/// [columns]. None of them holds a name, phone number or household code.
class NeedsService {
  const NeedsService({this.rowLoader});

  static const String viewName = 'area_need_summary';

  static const List<String> columns = [
    'shelter_id',
    'destination_pps',
    'target_area',
    'zone',
    'severity',
    'evacuee_count',
    'household_count',
    'water_level_m',
    'road_access',
    'blocked_road_count',
    'need_food_water',
    'supplied_food_water',
    'need_medical',
    'supplied_medical',
    'need_bedding',
    'supplied_bedding',
    'stock_match_pct',
    'shelter_status',
    'need_water',
    'infant_count',
  ];

  /// Words that must never appear in a column the app reads.
  static const List<String> personalFieldWords = [
    'name',
    'full_name',
    'phone',
    'email',
    'anonymous_code',
    'household_code',
    'resident',
    'ic_number',
  ];

  final AreaNeedRowLoader? rowLoader;

  /// Most severe areas first, then the most evacuees.
  Future<List<AreaNeed>> getAreaNeeds() async {
    final rows = await (rowLoader ?? _loadFromSupabase)(columns.join(','));
    final needs = rows.map(AreaNeed.fromRow).toList();
    needs.sort((a, b) {
      final bySeverity = b.severityRank.compareTo(a.severityRank);
      if (bySeverity != 0) return bySeverity;
      return b.evacueeCount.compareTo(a.evacueeCount);
    });
    return needs;
  }

  static Future<List<Map<String, dynamic>>> _loadFromSupabase(
    String columns,
  ) async {
    final data =
        await Supabase.instance.client.from(viewName).select(columns);
    return List<Map<String, dynamic>>.from(data);
  }
}
