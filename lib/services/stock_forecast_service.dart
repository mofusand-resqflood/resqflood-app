// ResQFlood | Shelter Manager | AI stock forecast (RQF-419)
import 'package:supabase_flutter/supabase_flutter.dart';

class StockForecast {
  final String stockItemId;
  final String name;
  final String category;
  final double quantity;
  final double minimumThreshold;
  final String unit;
  final String? shelterId;
  final String? organisationId;
  final double consumedLastWindow;
  final double burnRatePerHour;
  final double? hoursLeft;

  const StockForecast({
    required this.stockItemId,
    required this.name,
    required this.category,
    required this.quantity,
    required this.minimumThreshold,
    required this.unit,
    this.shelterId,
    this.organisationId,
    required this.consumedLastWindow,
    required this.burnRatePerHour,
    this.hoursLeft,
  });

  factory StockForecast.fromJson(Map<String, dynamic> json) {
    return StockForecast(
      stockItemId: json['stock_item_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unknown item',
      category: json['category']?.toString() ?? 'Other',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
      minimumThreshold: (json['minimum_threshold'] as num?)?.toDouble() ?? 0,
      unit: json['unit']?.toString() ?? 'pcs',
      shelterId: json['shelter_id']?.toString(),
      organisationId: json['organisation_id']?.toString(),
      consumedLastWindow:
      (json['consumed_last_window'] as num?)?.toDouble() ?? 0,
      burnRatePerHour: (json['burn_rate_per_hour'] as num?)?.toDouble() ?? 0,
      hoursLeft: (json['hours_left'] as num?)?.toDouble(),
    );
  }

  bool get isCritical => hoursLeft != null && hoursLeft! < 12;

  /// Suggested 24h replenishment quantity.
  double suggestedRestockQuantity({int coverageHours = 24}) {
    final needed = burnRatePerHour * coverageHours;
    if (needed < 1) return 1;
    return needed.ceilToDouble();
  }
}

class StockForecastService {
  StockForecastService._();
  static final StockForecastService instance = StockForecastService._();

  Future<List<StockForecast>> fetchForecast({
    String? shelterId,
    int windowHours = 24,
    double thresholdHours = 12,
  }) async {
    final res = await Supabase.instance.client.functions.invoke(
      'stock_forecast',
      body: {
        if (shelterId != null && shelterId.isNotEmpty) 'shelterId': shelterId,
        'windowHours': windowHours,
        'thresholdHours': thresholdHours,
      },
    );

    if (res.status != 200) {
      throw Exception('Forecast request failed (${res.status}): ${res.data}');
    }

    final data = res.data;
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    final list = (map['forecasts'] as List?) ?? const [];

    return list
        .map((e) => StockForecast.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Saves the emergency restock order and marks command + supplier notified.
  Future<String> dispatchEmergencyRestockOrder({
    required StockForecast forecast,
    required double quantity,
    required String unit,
    String? supplierContact,
    String? notes,
    String urgency = 'emergency',
  }) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    final hasSupplier =
        supplierContact != null && supplierContact.trim().isNotEmpty;

    final row = await client
        .from('restock_orders')
        .insert({
      'organisation_id': forecast.organisationId,
      'shelter_id': forecast.shelterId,
      'stock_item_id': forecast.stockItemId,
      'item_name': forecast.name,
      'quantity': quantity,
      'unit': unit,
      'urgency': urgency,
      'supplier_contact': supplierContact?.trim(),
      'notes': notes?.trim(),
      'status': 'dispatched',
      'supplier_notified': hasSupplier,
      'command_notified': true,
      'notification_method': 'placeholder',
      'created_by': userId,
    })
        .select('id')
        .single();

    return row['id'].toString();
  }
}