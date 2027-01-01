class RescueCase {
  final String id;
  final String caseRef;
  final String title;
  final String priority; // P1, P2, P3, P4
  final String status; // pending, assigned, in_progress, resolved
  final String? assignedTeamId;
  final double? latitude;
  final double? longitude;
  final bool isDuplicate;
  final bool isOfflineSync;
  final String source; // 'app', 'sms', 'offline_sync'
  final DateTime createdAt;

  // RQF-371: Incident information & photo evidence fields
  final int headcount;
  final List<String> vulnerableTags;
  final double? aiDepthMinMeters;
  final double? aiDepthMaxMeters;
  final String? waterDepthCategory;
  final String description;
  final List<String> photoPaths;

  /// RQF-389: the primary case when this case is linked as a duplicate.
  final String? duplicateOfCaseId;

  bool get isSmsOrigin => source == 'sms';

  bool get isLinkedDuplicate =>
      duplicateOfCaseId != null && duplicateOfCaseId!.trim().isNotEmpty;

  RescueCase({
    required this.id,
    required this.caseRef,
    required this.title,
    required this.priority,
    required this.status,
    this.assignedTeamId,
    this.latitude,
    this.longitude,
    required this.isDuplicate,
    required this.isOfflineSync,
    this.source = 'app',
    required this.createdAt,
    this.headcount = 1,
    this.vulnerableTags = const [],
    this.aiDepthMinMeters,
    this.aiDepthMaxMeters,
    this.waterDepthCategory,
    this.description = '',
    this.photoPaths = const [],
    this.duplicateOfCaseId,
  });

  factory RescueCase.fromJson(Map<String, dynamic> json) {
    final rawTags = json['victim_categories'] ?? json['vulnerable_tags'];
    final parsedTags = rawTags is List
        ? rawTags
              .map((e) => _formatVulnerableTag(e.toString()))
              .where((e) => e.isNotEmpty)
              .toList()
        : const <String>[];

    final rawPhotos = json['photo_paths'] ?? json['photo_urls'];
    final parsedPhotos = <String>[];
    if (rawPhotos is List) {
      for (final item in rawPhotos) {
        final str = item?.toString().trim() ?? '';
        if (str.isNotEmpty) parsedPhotos.add(str);
      }
    }
    final singlePhoto =
        (json['photo_path'] ?? json['photo_url'])?.toString().trim() ?? '';
    if (singlePhoto.isNotEmpty && !parsedPhotos.contains(singlePhoto)) {
      parsedPhotos.add(singlePhoto);
    }

    final minDepth = (json['ai_depth_min'] ?? json['water_depth_min_m'] as num?)
        ?.toDouble();
    final maxDepth = (json['ai_depth_max'] ?? json['water_depth_max_m'] as num?)
        ?.toDouble();

    final rawHeadcount = json['people_count'] ?? json['headcount'];
    final parsedHeadcount = rawHeadcount is num
        ? rawHeadcount.toInt()
        : int.tryParse('$rawHeadcount') ?? 1;

    final rawSource = json['source']?.toString().trim().toLowerCase();
    final parsedSource = (rawSource != null && rawSource.isNotEmpty)
        ? rawSource
        : (json['is_offline_sync'] == true ? 'offline_sync' : 'app');
    final offlineOrigin =
        json['is_offline_sync'] == true ||
        parsedSource == 'sms' ||
        parsedSource == 'offline_sync';

    return RescueCase(
      id: json['id']?.toString() ?? '',
      caseRef: json['case_ref']?.toString() ?? 'UNKNOWN',
      title:
          json['title']?.toString() ??
          json['help_type']?.toString() ??
          'Rescue Request',
      priority: json['priority']?.toString() ?? 'P4',
      status: json['status']?.toString() ?? 'pending',
      assignedTeamId: json['assigned_team_id']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      isDuplicate: json['is_duplicate'] == true,
      isOfflineSync: offlineOrigin,
      source: parsedSource,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now(),
      headcount: parsedHeadcount < 1 ? 1 : parsedHeadcount,
      vulnerableTags: parsedTags,
      aiDepthMinMeters: minDepth,
      aiDepthMaxMeters: maxDepth,
      waterDepthCategory: json['water_depth_category']?.toString(),
      description: json['description']?.toString() ?? '',
      photoPaths: parsedPhotos,
      duplicateOfCaseId: json['duplicate_of_case_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'case_ref': caseRef,
      'title': title,
      'priority': priority,
      'status': status,
      'assigned_team_id': assignedTeamId,
      'latitude': latitude,
      'longitude': longitude,
      'is_duplicate': isDuplicate,
      'is_offline_sync': isOfflineSync,
      'source': source,
      'created_at': createdAt.toIso8601String(),
      'people_count': headcount,
      'victim_categories': vulnerableTags,
      'ai_depth_min': aiDepthMinMeters,
      'ai_depth_max': aiDepthMaxMeters,
      'water_depth_category': waterDepthCategory,
      'description': description,
      'photo_paths': photoPaths,
      'duplicate_of_case_id': duplicateOfCaseId,
    };
  }

  static String _formatVulnerableTag(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    switch (trimmed.toLowerCase()) {
      case 'elderly':
        return 'Elderly';
      case 'child':
      case 'children':
        return 'Child';
      case 'disabled':
      case 'disability':
        return 'Disabled';
      case 'pregnant':
        return 'Pregnant';
      case 'pet':
      case 'pets':
        return 'Pets';
      default:
        return trimmed[0].toUpperCase() + trimmed.substring(1);
    }
  }
}
