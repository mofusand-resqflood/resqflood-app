class EquipmentItem {
  final String id;
  final String name;
  final String category; // boat, 4wd_truck, life_jackets, medical_kit, general
  final String teamId;
  final int quantity;
  final bool isAvailable;
  final String? teamName;

  EquipmentItem({
    required this.id,
    required this.name,
    required this.category,
    required this.teamId,
    required this.quantity,
    required this.isAvailable,
    this.teamName,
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

  bool get isReadyForDeployment => isAvailable && quantity > 0;
}