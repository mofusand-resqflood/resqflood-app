import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/stock_item.dart';

class StockService {
  Stream<List<StockItem>> getStockStream() {
    return Supabase.instance.client
        .from('stock_items')
        .stream(primaryKey: ['id'])
        .order('name', ascending: true)
        .map((data) => data.map((json) => StockItem.fromJson(json)).toList());
  }
}