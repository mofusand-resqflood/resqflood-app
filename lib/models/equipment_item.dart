class EquipmentItem {
  final String id;
  final String name;
  final String category; // boat, 4wd_truck, life_jackets, medical_kit, general
  final String teamId;
  final int quantity;
  final bool isAvailable;
  final String? teamName;

  // RQF-390: pre-shift readiness check.
  /// 'unchecked', 'ready', 'low_readiness' or 'unready'.
  final String readinessStatus;
  final DateTime? lastReadinessCheckAt;
  final String? readinessNotes;

  EquipmentItem({
    required this.id,
    required this.name,
    required this.category,
    required this.teamId,
    required this.quantity,
    required this.isAvailable,
    this.teamName,
    this.readinessStatus = 'unchecked',
    this.lastReadinessCheckAt,
    this.readinessNotes,
  });

  factory EquipmentItem.fromJson(Map<String, dynamic> json) {
    return EquipmentItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unnamed Equipment',
      category: json['category']?.toString() ?? 'general',
      teamId: json['team_id']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      isAvailable: json['is_available'] as bool? ?? true,
      teamName: json['team_name']?.toString(),
      readinessStatus: json['readiness_status']?.toString() ?? 'unchecked',
      lastReadinessCheckAt: DateTime.tryParse(
        json['last_readiness_check_at']?.toString() ?? '',
      ),
      readinessNotes: json['readiness_notes']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'team_id': teamId,
      'quantity': quantity,
      'is_available': isAvailable,
    };
  }

  String get categoryLabel {
    switch (category) {
      case 'boat':
        return 'Boat';
      case '4wd_truck':
        return '4WD Truck';
      case 'life_jackets':
        return 'Life Jackets';
      case 'medical_kit':
        return 'Medical Kit';
      default:
        return 'Equipment';
    }
  }

  String get readinessLabel {
    switch (readinessStatus) {
      case 'ready':
        return 'Ready';
      case 'low_readiness':
        return 'Low Readiness';
      case 'unready':
        return 'Unready';
      default:
        return 'Not Checked';
    }
  }

  /// True when the last check found at least one problem.
  bool get failedReadinessCheck =>
      readinessStatus == 'low_readiness' || readinessStatus == 'unready';

  bool get isReadyForDeployment =>
      isAvailable && quantity > 0 && !failedReadinessCheck;
}
