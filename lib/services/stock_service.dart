import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/stock_item.dart';

class StockService {
  // Returns an error stream (not a crash) when Supabase is not started,
  // for example in widget tests. StockScreen then shows its error message.
  Stream<List<StockItem>> getStockStream() {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Stream.error(StateError('Supabase is not initialised.'));
    }
    return client
        .from('stock_items')
        .stream(primaryKey: ['id'])
        .order('name', ascending: true)
        .map((data) => data.map((json) => StockItem.fromJson(json)).toList());
  }

  /// RQF-418: the most a manager can type or reach in one change.
  static const int maxQuantity = 1000000;

  /// RQF-418: checks a typed quantity before anything is saved.
  /// Returns the number, or throws a message the screen can show.
  static int parseQuantity(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw Exception('Enter a quantity.');

    final value = int.tryParse(trimmed);
    if (value == null) throw Exception('Enter a whole number.');
    if (value < 0) throw Exception('Quantity cannot be negative.');
    if (value > maxQuantity) {
      throw Exception('Quantity cannot be more than $maxQuantity.');
    }
    return value;
  }

  /// RQF-418: change the quantity by [delta] (for example -10 or +10).
  ///
  /// The database adds [delta] to the quantity it holds right now, refuses a
  /// result below 0, and saves the stock movement in the same step
  /// ("received" for a rise, "issued" for a fall). Returns the new quantity.
  Future<int> adjustStockQuantity({
    required StockItem item,
    required int delta,
  }) {
    if (delta == 0) return Future<int>.value(item.quantity);
    return _adjust(item.id, {'p_delta': delta});
  }

  /// RQF-418: set the quantity to a typed total.
  ///
  /// The database works out the change from the quantity it holds right now
  /// and saves a stock movement with the reason "adjustment", so a typed
  /// count is not mistaken for stock given out. Returns the new quantity.
  Future<int> setStockQuantity({
    required StockItem item,
    required int newQuantity,
  }) {
    if (newQuantity < 0) throw Exception('Quantity cannot be negative.');
    if (newQuantity > maxQuantity) {
      throw Exception('Quantity cannot be more than $maxQuantity.');
    }
    return _adjust(item.id, {
      'p_new_quantity': newQuantity,
      'p_reason': 'adjustment',
    });
  }

  Future<int> _adjust(String itemId, Map<String, dynamic> change) async {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      throw Exception('Stock cannot be saved right now.');
    }
    if (client.auth.currentUser == null) {
      throw Exception('You must be signed in to update stock.');
    }

    try {
      final result = await client.rpc(
        'adjust_stock_quantity',
        params: {'p_item_id': itemId, ...change},
      );
      return (result as num).toInt();
    } on PostgrestException catch (e) {
      throw Exception(_friendly(e));
    }
  }

  static String _friendly(PostgrestException e) {
    switch (e.code) {
      case '22003':
        return 'Quantity cannot be negative.';
      case 'P0002':
        return 'Stock item not found.';
      case '42501':
        return 'You cannot change stock for this shelter.';
      default:
        return e.message;
    }
  }
}
