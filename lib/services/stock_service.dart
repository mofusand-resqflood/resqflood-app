import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/stock_item.dart';

class StockService {
  // Handles Supabase not being initialised, such as in widget tests.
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
}
