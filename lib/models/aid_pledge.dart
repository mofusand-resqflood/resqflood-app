// ResQFlood | Shelter Manager | Pledge

/// Pre-filled values passed when opening [NewAidPledgeSheet] from the `+`
/// button, Home dashboard, or Needs tab (RQF-427).
class AidPledgePrefill {
  const AidPledgePrefill({
    this.sourceLabel,
    this.aidType,
    this.category,
    this.quantity,
    this.unit,
    this.targetArea,
    this.destinationPps,
    this.deliveryTime,
    this.convoyRequirements = const [],
    this.notes,
  });

  final String? sourceLabel;
  final String? aidType;
  final String? category;
  final double? quantity;
  final String? unit;
  final String? targetArea;
  final String? destinationPps;
  final DateTime? deliveryTime;
  final List<String> convoyRequirements;
  final String? notes;

  factory AidPledgePrefill.fromPlusButton() {
    return AidPledgePrefill(
      sourceLabel: 'Quick Pledge (+)',
      category: AidPledge.defaultCategory,
      unit: AidPledge.defaultUnit,
      targetArea: 'Shah Alam, Selangor',
      destinationPps: 'SMK Shah Alam Shelter',
      deliveryTime: DateTime.now().add(const Duration(hours: 2)),
      convoyRequirements: const [AidPledge.convoy4wdHighClearance],
    );
  }

  factory AidPledgePrefill.fromHomeQuickAction() {
    return AidPledgePrefill(
      sourceLabel: 'Home Quick Action',
      aidType: 'Ready-to-Eat Meals',
      category: 'Food & Water',
      quantity: 150,
      unit: 'packs',
      targetArea: 'Shah Alam, Selangor',
      destinationPps: 'SMK Shah Alam Shelter',
      deliveryTime: DateTime.now().add(const Duration(hours: 2)),
      convoyRequirements: const [
        AidPledge.convoy4wdHighClearance,
        AidPledge.convoyWaterproofWrap,
      ],
      notes: 'Hot meal packs for evening shelter distribution.',
    );
  }
}

/// Aid pledge registered by a shelter manager (RQF-427).
class AidPledge {
  const AidPledge({
    this.id,
    this.organisationId,
    this.shelterId,
    required this.aidType,
    required this.category,
    required this.quantity,
    required this.unit,
    required this.targetArea,
    required this.destinationPps,
    required this.deliveryTime,
    this.convoyRequirements = const [],
    this.notes = '',
    this.status = statusOffered,
    this.rejectionReason,
    this.createdAt,
  });

  static const String statusOffered = 'Offered';

  // RQF-429: the other pledge statuses shown on My Pledges.
  static const String statusAccepted = 'Accepted';
  static const String statusDelivered = 'Delivered';
  static const String statusCancelled = 'Cancelled';
  // RQF-443: set by a dispatcher / team lead rejecting an Offered pledge.
  static const String statusRejected = 'Rejected';

  static const String convoy4wdHighClearance = '4WD High-Clearance';
  static const String convoyWaterproofWrap = 'Waterproof Wrap';

  static const List<String> supportedConvoyRequirements = [
    convoy4wdHighClearance,
    convoyWaterproofWrap,
  ];

  static const String defaultCategory = 'Food & Water';
  static const String defaultUnit = 'cartons';

  static const List<String> categories = [
    'Food & Water',
    'Medical',
    'Hygiene',
    'Bedding & Shelter',
    'Baby & Elderly Care',
    'Logistics & Fuel',
  ];

  static const List<String> units = [
    'cartons',
    'packs',
    'boxes',
    'bottles',
    'kg',
    'pcs',
    'kits',
  ];

  static const List<String> presetAreas = [
    'Shah Alam, Selangor',
    'Klang, Selangor',
    'Petaling Jaya, Selangor',
    'Johor Bahru, Johor',
    'Kota Tinggi, Johor',
  ];

  static const List<String> presetPpsList = [
    'SMK Shah Alam Shelter',
    'Dewan Klang',
    'PJ Community Hall',
    'Dewan Raya Kampung Melayu',
    'Dewan Jubli Intan Kota Tinggi',
  ];

  final String? id;
  final String? organisationId;
  final String? shelterId;
  final String aidType;
  final String category;
  final double quantity;
  final String unit;
  final String targetArea;
  final String destinationPps;
  final DateTime deliveryTime;
  final List<String> convoyRequirements;
  final String notes;
  final String status;
  final String? rejectionReason;
  final DateTime? createdAt;

  bool get isOffered =>
      status.toLowerCase() == 'offered' || status.toLowerCase() == 'pledged';

  AidPledge copyWith({
    String? id,
    String? organisationId,
    String? shelterId,
    String? aidType,
    String? category,
    double? quantity,
    String? unit,
    String? targetArea,
    String? destinationPps,
    DateTime? deliveryTime,
    List<String>? convoyRequirements,
    String? notes,
    String? status,
    String? rejectionReason,
    DateTime? createdAt,
  }) {
    return AidPledge(
      id: id ?? this.id,
      organisationId: organisationId ?? this.organisationId,
      shelterId: shelterId ?? this.shelterId,
      aidType: aidType ?? this.aidType,
      category: category ?? this.category,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      targetArea: targetArea ?? this.targetArea,
      destinationPps: destinationPps ?? this.destinationPps,
      deliveryTime: deliveryTime ?? this.deliveryTime,
      convoyRequirements: convoyRequirements ?? this.convoyRequirements,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Maps RQF-427 domain status (`Offered`) to the `aid_pledges` DB check
  /// constraint (`pledged`, `in_transit`, `delivered`, `cancelled`, `rejected`).
  ///
  /// RQF-429: `Accepted` is stored as `in_transit`, so the table, the Home
  /// numbers, the Needs view and the overlap check keep working unchanged.
  /// RQF-443: `Rejected` is stored as `rejected`.
  static String toDbStatus(String appStatus) {
    final normalized = appStatus.trim().toLowerCase();
    if (normalized == 'offered' || normalized == 'pledged') {
      return 'pledged';
    }
    if (normalized == 'accepted' ||
        normalized == 'in_transit' ||
        normalized == 'in transit') {
      return 'in_transit';
    }
    if (normalized == 'delivered') {
      return 'delivered';
    }
    if (normalized == 'cancelled') {
      return 'cancelled';
    }
    if (normalized == 'rejected') {
      return 'rejected';
    }
    return 'pledged';
  }

  /// Maps a DB status back to the display status: `pledged` is Offered,
  /// `in_transit` is Accepted, `delivered` is Delivered, `rejected` is
  /// Rejected (RQF-427, RQF-429, RQF-443).
  static String fromDbStatus(String? dbStatus) {
    final normalized = (dbStatus ?? '').trim().toLowerCase();
    if (normalized.isEmpty ||
        normalized == 'pledged' ||
        normalized == 'offered') {
      return statusOffered;
    }
    if (normalized == 'accepted' ||
        normalized == 'in_transit' ||
        normalized == 'in transit') {
      return statusAccepted;
    }
    if (normalized == 'delivered') {
      return statusDelivered;
    }
    if (normalized == 'cancelled') {
      return statusCancelled;
    }
    if (normalized == 'rejected') {
      return statusRejected;
    }
    return dbStatus!.trim();
  }

  /// Builds a rich `item_name` summary for the base `public.aid_pledges` schema
  /// when extended RQF-427 columns are not present on the table.
  String toStructuredItemSummary() {
    final buffer = StringBuffer(
      '$aidType [$category] -> $destinationPps ($targetArea)',
    );
    if (convoyRequirements.isNotEmpty) {
      buffer.write(' | Convoy: ${convoyRequirements.join(', ')}');
    }
    if (notes.trim().isNotEmpty) {
      buffer.write(' | Notes: ${notes.trim()}');
    }
    return buffer.toString();
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      if (organisationId != null) 'organisation_id': organisationId,
      if (shelterId != null) 'shelter_id': shelterId,
      'aid_type': aidType,
      'category': category,
      'quantity': quantity,
      'unit': unit,
      'target_area': targetArea,
      'destination_pps': destinationPps,
      'delivery_time': deliveryTime.toUtc().toIso8601String(),
      'convoy_requirements': convoyRequirements,
      'notes': notes,
      'status': status,
      if (rejectionReason != null) 'rejection_reason': rejectionReason,
      if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toSupabaseBaseInsert({
    required String organisationId,
    required String shelterId,
    String? createdBy,
  }) {
    return {
      'organisation_id': organisationId,
      'shelter_id': shelterId,
      'item_name': toStructuredItemSummary(),
      'quantity': quantity,
      'unit': unit,
      'status': toDbStatus(status),
      if (createdBy != null && createdBy.isNotEmpty) 'created_by': createdBy,
    };
  }

  Map<String, dynamic> toSupabaseExtendedInsert({
    required String organisationId,
    required String shelterId,
    String? createdBy,
  }) {
    return {
      ...toSupabaseBaseInsert(
        organisationId: organisationId,
        shelterId: shelterId,
        createdBy: createdBy,
      ),
      'aid_type': aidType,
      'category': category,
      'target_area': targetArea,
      'destination_pps': destinationPps,
      'delivery_time': deliveryTime.toUtc().toIso8601String(),
      'convoy_requirements': convoyRequirements,
      'notes': notes,
    };
  }

  factory AidPledge.fromJson(Map<String, dynamic> json) {
    final rawReqs = json['convoy_requirements'];
    final reqs = rawReqs is List
        ? rawReqs.map((e) => e.toString()).toList()
        : const <String>[];

    final aidType = (json['aid_type'] as String?)?.trim().isNotEmpty == true
        ? (json['aid_type'] as String).trim()
        : ((json['item_name'] as String?)?.trim() ?? 'General Aid');

    final rawRejectionReason = (json['rejection_reason'] as String?)?.trim();

    return AidPledge(
      id: json['id']?.toString(),
      organisationId: json['organisation_id']?.toString(),
      shelterId: json['shelter_id']?.toString(),
      aidType: aidType,
      category: (json['category'] as String?)?.trim().isNotEmpty == true
          ? (json['category'] as String).trim()
          : defaultCategory,
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1,
      unit: (json['unit'] as String?)?.trim().isNotEmpty == true
          ? (json['unit'] as String).trim()
          : defaultUnit,
      targetArea: (json['target_area'] as String?)?.trim() ?? '',
      destinationPps: (json['destination_pps'] as String?)?.trim() ?? '',
      deliveryTime:
          DateTime.tryParse(json['delivery_time']?.toString() ?? '')
              ?.toLocal() ??
          DateTime.now(),
      convoyRequirements: reqs,
      notes: (json['notes'] as String?) ?? '',
      status: fromDbStatus(json['status']?.toString()),
      rejectionReason:
          (rawRejectionReason != null && rawRejectionReason.isNotEmpty)
          ? rawRejectionReason
          : null,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')
          ?.toLocal(),
    );
  }
}
