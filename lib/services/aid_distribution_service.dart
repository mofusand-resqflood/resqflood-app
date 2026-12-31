// ResQFlood | Shelter Manager | RQF-440: Aid distribution log service
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/household.dart';
import '../models/stock_item.dart';
import 'stock_service.dart';

class AidDistribution {
  const AidDistribution({
    required this.id,
    required this.householdCode,
    required this.itemName,
    required this.quantity,
    required this.distributedAt,
    this.shelterId,
    this.stockItemId,
    this.notes,
  });

  final String id;
  final String householdCode;
  final String itemName;
  final int quantity;
  final DateTime distributedAt;
  final String? shelterId;
  final String? stockItemId;
  final String? notes;

  factory AidDistribution.fromJson(Map<String, dynamic> json) => AidDistribution(
    id: json['id'] as String,
    householdCode: json['household_code'] as String,
    itemName: json['item_name'] as String,
    quantity: (json['quantity'] as num).toInt(),
    distributedAt: DateTime.parse(json['distributed_at'] as String),
    shelterId: json['shelter_id'] as String?,
    stockItemId: json['stock_item_id'] as String?,
    notes: json['notes'] as String?,
  );
}

class AidDistributionService {
  AidDistributionService({
    SupabaseClient? client,
    StockService? stockService,
  })  : _override = client,
        _stockService = stockService ?? StockService();

  final SupabaseClient? _override;
  final StockService _stockService;

  SupabaseClient get _client => _override ?? Supabase.instance.client;

  /// Returns recent distributions for an anonymous household code (newest first).
  Future<List<AidDistribution>> getRecentForHousehold(
      String householdCode, {
        int limit = 20,
      }) async {
    final code = _requireCode(householdCode);
    final rows = await _client
        .from('aid_distributions')
        .select()
        .eq('household_code', code)
        .order('distributed_at', ascending: false)
        .limit(limit);

    return (rows as List)
        .map((row) => AidDistribution.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// Logs an aid distribution. If [stockItem] is provided, deducts [quantity]
  /// from depot inventory via StockService (which records the stock movement).
  Future<AidDistribution> logDistribution({
    required String householdCode,
    required String itemName,
    required int quantity,
    String? shelterId,
    StockItem? stockItem,
    String? notes,
  }) async {
    final code = _requireCode(householdCode);
    if (quantity <= 0) {
      throw ArgumentError('Quantity must be greater than zero.');
    }
    final trimmedName = itemName.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Enter an item name.');
    }

    if (stockItem != null) {
      await _stockService.adjustStockQuantity(
        item: stockItem,
        delta: -quantity,
      );
    }

    final payload = <String, dynamic>{
      'household_code': code,
      'item_name': trimmedName,
      'quantity': quantity,
      if (shelterId != null) 'shelter_id': ?shelterId,
      if (stockItem != null) 'stock_item_id': stockItem.id,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (_client.auth.currentUser?.id != null)
        'distributed_by': _client.auth.currentUser!.id,
    };

    final inserted = await _client
        .from('aid_distributions')
        .insert(payload)
        .select()
        .single();

    return AidDistribution.fromJson(Map<String, dynamic>.from(inserted));
  }

  String _requireCode(String value) {
    final code = Household.parseCode(value);
    if (code == null) {
      throw const FormatException('This is not a valid household ID.');
    }
    return code;
  }
}