// ResQFlood | Shelter Manager | Pledge: overlap check (RQF-428)
import 'package:supabase_flutter/supabase_flutter.dart';
 
/// One open pledge from any team or agency that overlaps the draft pledge.
class OverlapPledgeEntry {
  const OverlapPledgeEntry({
    required this.id,
    required this.agencyName,
    required this.sector,
    required this.category,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.status,
    this.isMine = false,
  });
 
  final String id;
  final String agencyName;
  final String sector;
  final String category;
  final String itemName;
  final double quantity;
  final String unit;
  final String status;
 
  /// True when the pledge was made by the manager's own shelter.
  final bool isMine;
 
  factory OverlapPledgeEntry.fromJson(Map<String, dynamic> json) {
    return OverlapPledgeEntry(
      id: json['id']?.toString() ?? '',
      agencyName: json['agency_name']?.toString().trim().isNotEmpty == true
          ? json['agency_name'].toString().trim()
          : 'Another team',
      sector: json['sector']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
      unit: json['unit']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      isMine: json['mine'] == true,
    );
  }
 
  String get quantityText => quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();
}
 
/// What the overlap check found for one draft pledge.
class OverlapCheckResult {
  const OverlapCheckResult({
    required this.overlaps,
    required this.recommendation,
    required this.usedFallback,
  });
 
  final List<OverlapPledgeEntry> overlaps;
  final String recommendation;
 
  /// True when the rule sentence was used because the AI was unavailable.
  final bool usedFallback;
 
  bool get hasOverlap => overlaps.isNotEmpty;
  int get overlapCount => overlaps.length;
 
  factory OverlapCheckResult.fromJson(Map<String, dynamic> json) {
    final raw = json['overlaps'];
    return OverlapCheckResult(
      overlaps: raw is List
          ? raw
                .whereType<Map>()
                .map((e) => OverlapPledgeEntry.fromJson(
                      Map<String, dynamic>.from(e),
                    ))
                .toList()
          : const [],
      recommendation: json['recommendation']?.toString() ?? '',
      usedFallback: json['used_fallback'] != false,
    );
  }
}
 
typedef OverlapRemoteCall =
    Future<Map<String, dynamic>?> Function(Map<String, dynamic> body);
 
/// Asks the `pledge_overlap_check` Edge Function whether other teams or
/// agencies already pledged the same category for the same sector.
class PledgeOverlapService {
  PledgeOverlapService({OverlapRemoteCall? remoteCall})
    : _remoteCall = remoteCall;
 
  final OverlapRemoteCall? _remoteCall;
 
  /// False when there is no database connection set up (for example in
  /// tests or the offline demo), so the form can skip the check.
  bool get isAvailable {
    if (_remoteCall != null) return true;
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }
 
  /// Returns null when the check could not be done. The manager can still
  /// submit the pledge in that case.
  Future<OverlapCheckResult?> check({
    required String sector,
    required String category,
    String? itemName,
    double? quantity,
    String? unit,
  }) async {
    final body = <String, dynamic>{
      'sector': sector.trim(),
      'category': category,
      if (itemName != null && itemName.trim().isNotEmpty)
        'item_name': itemName.trim(),
      if (quantity != null) 'quantity': quantity,
      if (unit != null) 'unit': unit,
    };
 
    try {
      final custom = _remoteCall;
      Map<String, dynamic>? data;
      if (custom != null) {
        data = await custom(body);
      } else {
        final response = await Supabase.instance.client.functions.invoke(
          'pledge_overlap_check',
          body: body,
        );
        if (response.data is Map) {
          data = Map<String, dynamic>.from(response.data as Map);
        }
      }
      if (data == null || data['has_overlap'] == null) return null;
      return OverlapCheckResult.fromJson(data);
    } catch (_) {
      return null;
    }
  }
}
 