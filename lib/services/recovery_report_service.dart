// ResQFlood | RQF-445: Post-flood recovery reports.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class RecoveryReport {
  const RecoveryReport({
    required this.reportedAt,
    required this.electricityOk,
    required this.cleanWaterOk,
    required this.roadAccessOk,
    required this.structuralDamage,
    this.notes,
    this.photoPath,
    this.latitude,
    this.longitude,
  });

  final DateTime reportedAt;
  final bool electricityOk;
  final bool cleanWaterOk;
  final bool roadAccessOk;
  final bool structuralDamage;
  final String? notes;
  final String? photoPath;
  final double? latitude;
  final double? longitude;

  factory RecoveryReport.fromJson(Map<String, dynamic> json) => RecoveryReport(
    reportedAt: DateTime.parse(json['reported_at'] as String),
    electricityOk: json['electricity_ok'] == true,
    cleanWaterOk: json['clean_water_ok'] == true,
    roadAccessOk: json['road_access_ok'] == true,
    structuralDamage: json['structural_damage'] == true,
    notes: json['notes'] as String?,
    photoPath: json['photo_path'] as String?,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
  );
}

class RecoveryReportService {
  RecoveryReportService({SupabaseClient? client}) : _override = client;

  static const String photoBucket = 'recovery-photos';

  final SupabaseClient? _override;

  SupabaseClient get _client => _override ?? Supabase.instance.client;

  /// The newest reports. The database only returns other people's reports
  /// to a coordinator (dispatcher or team lead).
  Future<List<RecoveryReport>> latest({int limit = 100}) async {
    final rows = await _client
        .from('post_flood_reports')
        .select()
        .order('reported_at', ascending: false)
        .limit(limit);
    return [for (final row in rows) RecoveryReport.fromJson(row)];
  }

  /// A link to a private photo that stops working after five minutes.
  Future<String> photoUrl(String path) =>
      _client.storage.from(photoBucket).createSignedUrl(path, 300);

  /// The web file picker can return PNG or WebP instead of JPEG.
  static String imageType(Uint8List bytes) {
    if (bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50) {
      return 'image/png';
    }
    if (bytes.length > 11 && bytes[0] == 0x52 && bytes[8] == 0x57) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }
}
