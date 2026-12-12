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

/// Convoy, drivers and steps (row of `public.convoys` + its steps).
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

  /// Labels for steps 1 to 5. Always the names in [kDeliveryStepNames]
  /// (RQF-422), so old rows with other labels (for example the RQF-412
  /// sample labels Planned / Loaded / En route / Arrived / Delivered) show
  /// the same names as the stepper. Rows are matched by `step_order`.
  List<String> get stepLabels => List<String>.of(kDeliveryStepNames);

  /// The step row with this order (1 to 5), or null when there is none.
  ConvoyStep? stepAt(int order) {
    for (final step in steps) {
      if (step.stepOrder == order) return step;
    }
    return null;
  }

  /// Number of steps reached, from 0 (not started) to 5 (delivered).
  ///
  /// With step rows: the done steps counted from step 1 without a gap.
  /// Without step rows: planned = 0, en_route = 2, arrived = 5.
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

  Convoy copyWith({String? status, List<ConvoyStep>? steps}) {
    return Convoy(
      id: id,
      code: code,
      status: status ?? this.status,
      vehicleCount: vehicleCount,
      driverNames: driverNames,
      departureAt: departureAt,
      etaAt: etaAt,
      steps: steps ?? this.steps,
    );
  }

  factory Convoy.fromJson(Map<String, dynamic> json) {
    final rawDrivers = json['driver_names'];
    return Convoy(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? 'Convoy',
      status: json['status'] as String? ?? 'planned',
      vehicleCount: (json['vehicle_count'] as num?)?.toInt() ?? 1,
      driverNames: rawDrivers is List
          ? rawDrivers
                .whereType<String>()
                .map((name) => name.trim())
                .where((name) => name.isNotEmpty)
                .toList()
          : const [],
      departureAt: DateTime.tryParse(json['departure_at'] as String? ?? '')
          ?.toLocal(),
      etaAt: DateTime.tryParse(json['arrival_at'] as String? ?? '')?.toLocal(),
    );
  }
}