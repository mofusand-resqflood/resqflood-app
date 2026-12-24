import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/stock_item.dart';

class StockService {
  Stream<List<StockItem>> getStockStream() {
    return Supabase.instance.client
        .from('stock_items')
        .stream(primaryKey: ['id'])
        .order('name', ascending: true)
        .map((data) =>
        data.map((json) => StockItem.fromJson(json)).toList());
  }

  /// RQF-418: adjust quantity by [delta].
  /// Validates the resulting quantity is not negative, updates
  /// stock_items.quantity and writes a stock_movements row.
  Future<void> adjustStockQuantity({
    required StockItem item,
    required int delta,
  }) async {
    if (delta == 0) return;

    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('You must be signed in to update stock.');
    }

    final row = await db
        .from('stock_items')
        .select('quantity, organisation_id, shelter_id')
        .eq('id', item.id)
        .maybeSingle();

    if (row == null) {
      throw Exception('Stock item not found.');
    }

    final current = (row['quantity'] as num?)?.toInt() ?? 0;
    final newQty = current + delta;
    if (newQty < 0) {
      throw Exception('Quantity cannot be negative.');
    }

    await db.from('stock_items').update({'quantity': newQty}).eq('id', item.id);

    await db.from('stock_movements').insert({
      'stock_item_id': item.id,
      'organisation_id': row['organisation_id'],
      'shelter_id': row['shelter_id'],
      'delta': delta,
      'reason': delta > 0 ? 'received' : 'issued',
      'created_by': userId,
    });
  }

  /// RQF-418: set an absolute quantity; computes the delta from the
  /// current DB value and writes a stock movement.
  Future<void> setStockQuantity({
    required StockItem item,
    required int newQuantity,
  }) async {
    if (newQuantity < 0) {
      throw Exception('Quantity cannot be negative.');
    }

    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('You must be signed in to update stock.');
    }

    final row = await db
        .from('stock_items')
        .select('quantity, organisation_id, shelter_id')
        .eq('id', item.id)
        .maybeSingle();

    if (row == null) {
      throw Exception('Stock item not found.');
    }

    final current = (row['quantity'] as num?)?.toInt() ?? 0;
    final delta = newQuantity - current;
    if (delta == 0) return;

    await db
        .from('stock_items')
        .update({'quantity': newQuantity})
        .eq('id', item.id);

    await db.from('stock_movements').insert({
      'stock_item_id': item.id,
      'organisation_id': row['organisation_id'],
      'shelter_id': row['shelter_id'],
      'delta': delta,
      'reason': delta > 0 ? 'received' : 'issued',
      'created_by': userId,
    });
  }
}