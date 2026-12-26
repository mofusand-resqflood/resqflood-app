class EquipmentItem {
  final String id;
  final String name;
  final String category; // boat, 4wd_truck, life_jackets, medical_kit, general
  final String teamId;
  final int quantity;
  final bool isAvailable;
  final String? teamName;

  // RQF-390: Pre-shift readiness checklist fields
  final bool? fuelBatteryOk;
  final bool? lifeJacketsOk;
  final bool? firstAidOk;
  final bool? commsOk;
  final String readinessStatus; // unchecked, ready, low_readiness, unready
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
    this.fuelBatteryOk,
    this.lifeJacketsOk,
    this.firstAidOk,
    this.commsOk,
    this.readinessStatus = 'unchecked',
    this.lastReadinessCheckAt,
    this.readinessNotes,
  });

  factory EquipmentItem.fromJson(Map<String, dynamic> json) {
    final checkedAtRaw = json['last_readiness_check_at']?.toString();
    return EquipmentItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unnamed Equipment',
      category: json['category']?.toString() ?? 'general',
      teamId: json['team_id']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      isAvailable: json['is_available'] as bool? ?? true,
      teamName: json['team_name']?.toString(),
      fuelBatteryOk: json['fuel_battery_ok'] as bool?,
      lifeJacketsOk: json['life_jackets_ok'] as bool?,
      firstAidOk: json['first_aid_ok'] as bool?,
      commsOk: json['comms_ok'] as bool?,
      readinessStatus: json['readiness_status']?.toString() ?? 'unchecked',
      lastReadinessCheckAt:
      checkedAtRaw != null ? DateTime.tryParse(checkedAtRaw) : null,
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
      'fuel_battery_ok': fuelBatteryOk,
      'life_jackets_ok': lifeJacketsOk,
      'first_aid_ok': firstAidOk,
      'comms_ok': commsOk,
      'readiness_status': readinessStatus,
      'last_readiness_check_at': lastReadinessCheckAt?.toUtc().toIso8601String(),
      'readiness_notes': readinessNotes,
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

  /// True when the item is unavailable, out of stock, or flagged in checklist.
  bool get isFlaggedForDispatch =>
      !isAvailable ||
          quantity <= 0 ||
          readinessStatus == 'low_readiness' ||
          readinessStatus == 'unready';

  /// Only available, in-stock, and not explicitly marked unready count as ready.
  bool get isReadyForDeployment =>
      isAvailable && quantity > 0 && readinessStatus != 'unready';
}