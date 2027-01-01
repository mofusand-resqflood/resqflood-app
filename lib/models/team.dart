class Team {
  final String id;
  final String name;
  final String zoneName;
  final String status; // 'available', 'en_route', 'on_scene' (also accepts legacy 'deployed')
  final int currentLoad;
  final int maxLoad;
  final bool isActive;

  const Team({
    required this.id,
    required this.name,
    required this.zoneName,
    required this.status,
    this.currentLoad = 0,
    this.maxLoad = 3,
    this.isActive = true,
  });

  /// Canonical status key used for filtering:
  /// 'available', 'en_route', or 'on_scene'.
  String get normalizedStatus {
    final s = status.trim().toLowerCase().replaceAll(' ', '_');
    switch (s) {
      case 'available':
        return 'available';
      case 'en_route':
      case 'enroute':
      case 'deployed':
        return 'en_route';
      case 'on_scene':
      case 'onscene':
      case 'arrived':
        return 'on_scene';
      default:
        return s.isEmpty ? 'available' : s;
    }
  }

  /// Human-readable status label required by RQF-379.
  String get statusLabel {
    switch (normalizedStatus) {
      case 'available':
        return 'Available';
      case 'en_route':
        return 'En Route';
      case 'on_scene':
        return 'On Scene';
      default:
        return status;
    }
  }

  Team copyWith({
    String? id,
    String? name,
    String? zoneName,
    String? status,
    int? currentLoad,
    int? maxLoad,
    bool? isActive,
  }) {
    return Team(
      id: id ?? this.id,
      name: name ?? this.name,
      zoneName: zoneName ?? this.zoneName,
      status: status ?? this.status,
      currentLoad: currentLoad ?? this.currentLoad,
      maxLoad: maxLoad ?? this.maxLoad,
      isActive: isActive ?? this.isActive,
    );
  }

  factory Team.fromJson(Map<String, dynamic> json) {
    final rawZone = (json['zone_name'] ?? json['zone'] ?? '').toString().trim();
    final parsedLoad = _parseInt(
      json['current_load'] ?? json['active_cases'],
      fallback: 0,
    );
    final parsedMax = _parseInt(
      json['max_load'] ?? json['capacity'],
      fallback: 3,
    );

    return Team(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Unknown Team').toString(),
      zoneName: rawZone.isEmpty ? 'Unassigned Zone' : rawZone,
      status: (json['status'] ?? 'available').toString(),
      currentLoad: parsedLoad < 0 ? 0 : parsedLoad,
      maxLoad: parsedMax <= 0 ? 3 : parsedMax,
      isActive: json['is_active'] is bool ? json['is_active'] as bool : true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'zone_name': zoneName,
      'status': status,
      'current_load': currentLoad,
      'max_load': maxLoad,
      'is_active': isActive,
    };
  }

  static int _parseInt(dynamic value, {required int fallback}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }
}
