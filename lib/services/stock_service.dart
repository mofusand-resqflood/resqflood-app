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
}