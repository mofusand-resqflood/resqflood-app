// ResQFlood | Shelter Manager | AI stock forecast (RQF-419)
import 'package:supabase_flutter/supabase_flutter.dart';

class StockForecast {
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

  bool get isCritical =>
      hoursLeft != null && hoursLeft! < StockForecastService.criticalHours;

  /// Suggested replenishment quantity for [coverageHours] of use.
  double suggestedRestockQuantity({int coverageHours = 24}) {
    final needed = burnRatePerHour * coverageHours;
    if (needed < 1) return 1;
    return needed.ceilToDouble();
  }
}

/// Loads the forecast rows. Tests pass a fake. The app calls the Edge Function.
typedef ForecastLoader = Future<List<Map<String, dynamic>>> Function({
  String? shelterId,
  int windowHours,
  double thresholdHours,
});

/// Saves one restock order row and returns its id. Tests pass a fake.
typedef RestockOrderWriter = Future<String> Function(Map<String, dynamic> row);

class StockForecastService {
  StockForecastService({this.forecastLoader, this.orderWriter});

  static final StockForecastService instance = StockForecastService();

  /// Items with fewer hours left than this are "critical".
  static const double criticalHours = 12;

  final ForecastLoader? forecastLoader;
  final RestockOrderWriter? orderWriter;

  Future<List<StockForecast>> fetchForecast({
    String? shelterId,
    int windowHours = 24,
    double thresholdHours = criticalHours,
  }) async {
    final rows = await (forecastLoader ?? _loadFromEdgeFunction)(
      shelterId: shelterId,
      windowHours: windowHours,
      thresholdHours: thresholdHours,
    );
    return rows.map(StockForecast.fromJson).toList();
  }

  static Future<List<Map<String, dynamic>>> _loadFromEdgeFunction({
    String? shelterId,
    int windowHours = 24,
    double thresholdHours = criticalHours,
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
      throw Exception('Forecast request failed (${res.status})');
    }
    final data = res.data;
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    final list = (map['forecasts'] as List?) ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// The row saved for an emergency restock order.
  ///
  /// ASSUMPTION TO CONFIRM (from the story): the app has no way yet to send a
  /// message to the supplier or to command. So both "notified" flags are
  /// false and the method is "pending". They are never set to true without a
  /// real message.
  static Map<String, dynamic> buildOrderRow({
    required StockForecast forecast,
    required double quantity,
    required String unit,
    String? supplierContact,
    String? notes,
    String? userId,
    String urgency = 'emergency',
  }) {
    final contact = supplierContact?.trim() ?? '';
    final note = notes?.trim() ?? '';
    return {
      'organisation_id': forecast.organisationId,
      'shelter_id': forecast.shelterId,
      'stock_item_id': forecast.stockItemId,
      'item_name': forecast.name,
      'quantity': quantity,
      'unit': unit,
      'urgency': urgency,
      'supplier_contact': contact.isEmpty ? null : contact,
      'notes': note.isEmpty ? null : note,
      'status': 'dispatched',
      'supplier_notified': false,
      'command_notified': false,
      'notification_method': 'pending',
      'created_by': userId,
    };
  }

  /// Saves the emergency restock order and returns its id.
  Future<String> dispatchEmergencyRestockOrder({
    required StockForecast forecast,
    required double quantity,
    required String unit,
    String? supplierContact,
    String? notes,
    String urgency = 'emergency',
  }) async {
    if (quantity <= 0) {
      throw ArgumentError.value(quantity, 'quantity', 'must be above 0');
    }
    final row = buildOrderRow(
      forecast: forecast,
      quantity: quantity,
      unit: unit,
      supplierContact: supplierContact,
      notes: notes,
      userId: orderWriter == null
          ? Supabase.instance.client.auth.currentUser?.id
          : null,
      urgency: urgency,
    );
    if (orderWriter != null) return orderWriter!(row);

    final saved = await Supabase.instance.client
        .from('restock_orders')
        .insert(row)
        .select('id')
        .single();
    return saved['id'].toString();
  }
}
