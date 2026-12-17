// ResQFlood | Shelter Manager | Deliver

/// The 5 delivery steps, in order (RQF-422).
///
/// ASSUMPTION: these names are not confirmed yet. Confirm them with the
/// supervisor. To rename a step, change it here only: the Deliver stepper,
/// the Home card and new `convoy_steps` rows all read this list.
const List<String> kDeliveryStepNames = [
  'Loaded',
  'Departed Depot',
  'In Transit',
  'Arrived at PPS',
  'Delivered',
];

/// One stop or stage of a convoy (row of `public.convoy_steps`).
class ConvoyStep {
  const ConvoyStep({
    required this.stepOrder,
    required this.label,
    required this.status,
    this.updatedAt,
  });

  final int stepOrder;
  final String label;

  /// One of `pending`, `arrived`, `skipped`.
  final String status;

  /// Last change of this row (`convoy_steps.updated_at`). Steps only move
  /// from pending to done once, so for a done step this is the time the
  /// step was reached.
  final DateTime? updatedAt;

  bool get isDone => status == 'arrived' || status == 'skipped';

  /// Time this step was reached, or null while it is still pending.
  DateTime? get reachedAt => isDone ? updatedAt : null;

  ConvoyStep copyWith({String? status, DateTime? updatedAt}) {
    return ConvoyStep(
      stepOrder: stepOrder,
      label: label,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory ConvoyStep.fromJson(Map<String, dynamic> json) {
    return ConvoyStep(
      stepOrder: (json['step_order'] as num?)?.toInt() ?? 0,
      label: (json['label'] as String?)?.trim().isNotEmpty == true
          ? (json['label'] as String).trim()
          : 'Step',
      status: json['status'] as String? ?? 'pending',
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '')
          ?.toLocal(),
    );
  }
}

/// Convoy, drivers, drop-off, radio, cargo and steps (RQF-421 & RQF-422).
class Convoy {
  const Convoy({
    required this.id,
    required this.code,
    required this.status,
    this.vehicleCount = 1,
    this.driverNames = const [],
    this.departureAt,
    this.etaAt,
    this.steps = const [],
    this.shelterId,
    this.destinationPps = 'SMK Shah Alam Shelter',
    this.destinationAddress = 'Shah Alam, Selangor',
    this.radioChannel = 'CH-4 (156.8 MHz)',
    this.vehicles = const [],
    this.cargoItems = const [],
  });

  /// Number of delivery steps.
  static int get totalSteps => kDeliveryStepNames.length;

  /// Step names shown everywhere. See [kDeliveryStepNames].
  static const List<String> defaultStepLabels = kDeliveryStepNames;

  final String id;
  final String code;

  /// One of `planned`, `en_route`, `arrived`, `cancelled`.
  final String status;
  final int vehicleCount;
  final List<String> driverNames;
  final DateTime? departureAt;

  /// Expected arrival time. Read from `convoys.arrival_at`.
  final DateTime? etaAt;
  final List<ConvoyStep> steps;

  // RQF-421: Drop-off and team information fields
  final String? shelterId;
  final String destinationPps;
  final String destinationAddress;
  final String radioChannel;
  final List<String> vehicles;
  final List<String> cargoItems;

  /// A convoy is active while it is planned or on the road.
  bool get isActive => status == 'planned' || status == 'en_route';

  String get statusLabel {
    switch (status) {
      case 'planned':
        return 'Planned';
      case 'en_route':
        return 'En route';
      case 'arrived':
        return 'Arrived';
      case 'cancelled':
        return 'Cancelled';
      default:
        return 'Unknown';
    }
  }

  /// Display list of vehicles; falls back to a concise count label when
  /// individual vehicle names/plates are not stored yet.
  List<String> get displayVehicles => vehicles.isNotEmpty
      ? vehicles
      : ['$vehicleCount convoy ${vehicleCount == 1 ? 'vehicle' : 'vehicles'}'];

  /// Labels for steps 1 to 5. Always the names in [kDeliveryStepNames]
  /// (RQF-422), so old rows with other labels show the same names as the
  /// stepper. Rows are matched by `step_order`.
  List<String> get stepLabels => List<String>.of(kDeliveryStepNames);

  /// The step row with this order (1 to 5), or null when there is none.
  ConvoyStep? stepAt(int order) {
    for (final step in steps) {
      if (step.stepOrder == order) return step;
    }
    return null;
  }

  /// Number of steps reached, from 0 (not started) to 5 (delivered).
  int get currentStep {
    if (steps.isNotEmpty) {
      var reached = 0;
      for (var order = 1; order <= totalSteps; order++) {
        final step = stepAt(order);
        if (step == null || !step.isDone) break;
        reached = order;
      }
      return reached;
    }
    switch (status) {
      case 'en_route':
        return 2;
      case 'arrived':
        return totalSteps;
      default:
        return 0;
    }
  }

  /// The only step that may be tapped next (1 to 5), or null when all
  /// steps are done.
  int? get nextStep => currentStep < totalSteps ? currentStep + 1 : null;

  /// Time the latest reached step was reached, or null.
  DateTime? get lastStepAt {
    final current = currentStep;
    if (current == 0) return null;
    return stepAt(current)?.reachedAt;
  }

  /// True when every step from 1 to 5 is done.
  bool get isDelivered => currentStep >= totalSteps;

  /// Sample convoy aligned with `supabase/seed_shelter_manager.sql` (RQF-421).
  factory Convoy.sample() {
    return const Convoy(
      id: '50000000-0000-4000-8000-000000000001',
      shelterId: '20000000-0000-4000-8000-000000000001',
      code: 'CONVOY-001',
      status: 'en_route',
      vehicleCount: 2,
      driverNames: ['Driver Hassan', 'Driver Lim'],
      destinationPps: 'SMK Shah Alam Shelter',
      destinationAddress: 'Jalan Pendidikan 1, Shah Alam, Selangor',
      radioChannel: 'CH-4 (156.8 MHz)',
      vehicles: ['4WD Hilux (WXY 4210)', 'Lorry 3-Ton (VAB 8821)'],
      cargoItems: [
        'Rice · 200 kg',
        'Bottled Water · 500 bottles',
        'Blankets · 100 pcs',
      ],
      steps: [
        ConvoyStep(stepOrder: 1, label: 'Loaded', status: 'arrived'),
        ConvoyStep(stepOrder: 2, label: 'Departed Depot', status: 'arrived'),
        ConvoyStep(stepOrder: 3, label: 'In Transit', status: 'pending'),
        ConvoyStep(stepOrder: 4, label: 'Arrived at PPS', status: 'pending'),
        ConvoyStep(stepOrder: 5, label: 'Delivered', status: 'pending'),
      ],
    );
  }

  Convoy copyWith({
    String? status,
    List<ConvoyStep>? steps,
    String? destinationPps,
    String? destinationAddress,
    String? radioChannel,
    List<String>? vehicles,
    List<String>? cargoItems,
  }) {
    return Convoy(
      id: id,
      code: code,
      status: status ?? this.status,
      vehicleCount: vehicleCount,
      driverNames: driverNames,
      departureAt: departureAt,
      etaAt: etaAt,
      steps: steps ?? this.steps,
      shelterId: shelterId,
      destinationPps: destinationPps ?? this.destinationPps,
      destinationAddress: destinationAddress ?? this.destinationAddress,
      radioChannel: radioChannel ?? this.radioChannel,
      vehicles: vehicles ?? this.vehicles,
      cargoItems: cargoItems ?? this.cargoItems,
    );
  }

  factory Convoy.fromJson(Map<String, dynamic> json) {
    final rawDrivers = json['driver_names'];
    final rawVehicles = json['vehicles'];
    final rawCargo = json['cargo_items'];

    List<String> toStringList(dynamic value) {
      if (value is! List) return const [];
      return value
          .whereType<String>()
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }

    return Convoy(
      id: json['id'] as String? ?? '',
      shelterId: json['shelter_id'] as String?,
      code: json['code'] as String? ?? 'Convoy',
      status: json['status'] as String? ?? 'planned',
      vehicleCount: (json['vehicle_count'] as num?)?.toInt() ?? 1,
      driverNames: toStringList(rawDrivers),
      departureAt: DateTime.tryParse(json['departure_at'] as String? ?? '')
          ?.toLocal(),
      etaAt: DateTime.tryParse(json['arrival_at'] as String? ?? '')?.toLocal(),
      destinationPps:
          (json['destination_pps'] as String?)?.trim().isNotEmpty == true
              ? (json['destination_pps'] as String).trim()
              : 'SMK Shah Alam Shelter',
      destinationAddress:
          (json['destination_address'] as String?)?.trim().isNotEmpty == true
              ? (json['destination_address'] as String).trim()
              : 'Shah Alam, Selangor',
      radioChannel:
          (json['radio_channel'] as String?)?.trim().isNotEmpty == true
              ? (json['radio_channel'] as String).trim()
              : 'CH-4 (156.8 MHz)',
      vehicles: toStringList(rawVehicles),
      cargoItems: toStringList(rawCargo),
    );
  }
}