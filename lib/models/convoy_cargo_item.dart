// ResQFlood | Shelter Manager | Deliver: convoy cargo and unloading checklist
class ConvoyCargoItem {
  final String id;
  final String convoyId;
  final String itemName;
  final String unit;
  final double expectedQuantity;
  final double? receivedQuantity;
  final double damagedQuantity;
  final double missingQuantity;
  final String? storageNote;
  final bool isChecked;
  final DateTime? checkedAt;

  const ConvoyCargoItem({
    required this.id,
    required this.convoyId,
    required this.itemName,
    this.unit = 'pcs',
    required this.expectedQuantity,
    this.receivedQuantity,
    this.damagedQuantity = 0,
    this.missingQuantity = 0,
    this.storageNote,
    this.isChecked = false,
    this.checkedAt,
  });

  double get effectiveReceived {
    if (receivedQuantity != null) return receivedQuantity!;
    final v = expectedQuantity - damagedQuantity - missingQuantity;
    return v < 0 ? 0 : v;
  }

  bool get hasDiscrepancy => damagedQuantity > 0 || missingQuantity > 0;

  /// Returns null when the three quantities are allowed for a line that
  /// expects [expected], otherwise a short reason for the user.
  static String? checkQuantities({
    required double? received,
    required double damaged,
    required double missing,
    required double expected,
  }) {
    if (received == null || received < 0 || damaged < 0 || missing < 0) {
      return 'Enter numbers that are 0 or more.';
    }
    if (received + damaged + missing > expected + 0.001) {
      return 'Received + damaged + missing cannot be more than expected.';
    }
    return null;
  }

  /// The checklist can be confirmed only when there is cargo and every line
  /// is checked.
  static bool allChecked(List<ConvoyCargoItem> items) =>
      items.isNotEmpty && items.every((item) => item.isChecked);

  factory ConvoyCargoItem.fromJson(Map<String, dynamic> json) {
    return ConvoyCargoItem(
      id: json['id']?.toString() ?? '',
      convoyId: json['convoy_id']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? 'Unknown item',
      unit: json['unit']?.toString() ?? 'pcs',
      expectedQuantity: (json['expected_quantity'] as num?)?.toDouble() ?? 0,
      receivedQuantity: (json['received_quantity'] as num?)?.toDouble(),
      damagedQuantity: (json['damaged_quantity'] as num?)?.toDouble() ?? 0,
      missingQuantity: (json['missing_quantity'] as num?)?.toDouble() ?? 0,
      storageNote: json['storage_note']?.toString(),
      isChecked: json['is_checked'] == true,
      checkedAt: json['checked_at'] != null
          ? DateTime.tryParse(json['checked_at'].toString())?.toLocal()
          : null,
    );
  }
}

class UnloadingChecklist {
  final String id;
  final String convoyId;
  final String? generalNotes;
  final bool isComplete;
  final String? confirmedBy;
  final DateTime? confirmedAt;

  const UnloadingChecklist({
    required this.id,
    required this.convoyId,
    this.generalNotes,
    this.isComplete = false,
    this.confirmedBy,
    this.confirmedAt,
  });

  factory UnloadingChecklist.fromJson(Map<String, dynamic> json) {
    return UnloadingChecklist(
      id: json['id']?.toString() ?? '',
      convoyId: json['convoy_id']?.toString() ?? '',
      generalNotes: json['general_notes']?.toString(),
      isComplete: json['is_complete'] == true,
      confirmedBy: json['confirmed_by']?.toString(),
      confirmedAt: json['confirmed_at'] != null
          ? DateTime.tryParse(json['confirmed_at'].toString())?.toLocal()
          : null,
    );
  }
}
