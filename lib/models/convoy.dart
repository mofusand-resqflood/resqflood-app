// ResQFlood | Shelter Manager | Deliver

/// One stop or stage of a convoy (row of `public.convoy_steps`).
class ConvoyStep {
  const ConvoyStep({
    required this.stepOrder,
    required this.label,
    required this.status,
  });

  final int stepOrder;
  final String label;

  /// One of `pending`, `arrived`, `skipped`.
  final String status;

  bool get isDone => status == 'arrived' || status == 'skipped';

  factory ConvoyStep.fromJson(Map<String, dynamic> json) {
    return ConvoyStep(
      stepOrder: (json['step_order'] as num?)?.toInt() ?? 0,
      label: (json['label'] as String?)?.trim().isNotEmpty == true
          ? (json['label'] as String).trim()
          : 'Step',
      status: json['status'] as String? ?? 'pending',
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

  /// Number of steps shown on the Home progress bar.
  static const int totalSteps = 5;

  /// Default labels used when the convoy has no step rows yet.
  static const List<String> defaultStepLabels = [
    'Planned',
    'Loaded',
    'En route',
    'Arrived',
    'Delivered',
  ];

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

  /// Labels for steps 1 to 5. Uses the convoy's own step rows when they
  /// exist, and fills any missing step with the default label.
  List<String> get stepLabels {
    final ordered = [...steps]
      ..sort((a, b) => a.stepOrder.compareTo(b.stepOrder));
    return List<String>.generate(totalSteps, (i) {
      return i < ordered.length ? ordered[i].label : defaultStepLabels[i];
    });
  }

  /// Current step from 1 to 5.
  ///
  /// With step rows: the first step that is not done yet (5 when all done).
  /// Without step rows: planned = 1, en_route = 3, arrived = 4.
  int get currentStep {
    if (steps.isNotEmpty) {
      final ordered = [...steps]
        ..sort((a, b) => a.stepOrder.compareTo(b.stepOrder));
      final firstFive = ordered.take(totalSteps).toList();
      final done = firstFive.takeWhile((s) => s.isDone).length;
      return (done + 1).clamp(1, totalSteps);
    }
    switch (status) {
      case 'en_route':
        return 3;
      case 'arrived':
        return 4;
      default:
        return 1;
    }
  }

  Convoy copyWith({List<ConvoyStep>? steps}) {
    return Convoy(
      id: id,
      code: code,
      status: status,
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