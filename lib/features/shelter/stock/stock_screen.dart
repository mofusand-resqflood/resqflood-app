import 'package:flutter/material.dart';

import '../../../models/stock_item.dart';
import '../../../services/stock_service.dart';
import 'widgets/inventory_filter_bar.dart';
import 'widgets/inventory_item_tile.dart';
import 'widgets/stock_forecast_card.dart';

class StockScreen extends StatefulWidget {
  const StockScreen({super.key, this.stockService});

  /// Tests pass a fake service. The app uses the real one.
  final StockService? stockService;

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  late final StockService _service = widget.stockService ?? StockService();

  String _searchQuery = '';
  String _selectedCategory = 'All';
  bool _showLowStockOnly = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InventoryFilterBar(
          searchQuery: _searchQuery,
          selectedCategory: _selectedCategory,
          showLowStockOnly: _showLowStockOnly,
          onSearchChanged: (val) => setState(() => _searchQuery = val),
          onCategoryChanged: (val) => setState(() => _selectedCategory = val),
          onLowStockToggled: (val) => setState(() => _showLowStockOnly = val),
        ),
        Expanded(
          child: StreamBuilder<List<StockItem>>(
            stream: _service.getStockStream(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Error: ${snapshot.error}'));
              }

              final allItems = snapshot.data ?? [];

              // Apply Filters
              final filteredItems = allItems.where((item) {
                final matchesSearch = item.name.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                );
                final matchesCategory =
                    _selectedCategory == 'All' ||
                    item.category == _selectedCategory;
                final matchesLowStock = !_showLowStockOnly || item.isLowStock;
                return matchesSearch && matchesCategory && matchesLowStock;
              }).toList();

              final itemCount = filteredItems.isEmpty
                  ? 2
                  : filteredItems.length + 1;

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: itemCount,
                itemBuilder: (context, index) {
                  // 👇 RQF-419: AI Stock Forecast at the top
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: StockForecastCard(
                        onDispatched: () {
                          // Stream refreshes automatically if stock_items changes.
                          setState(() {});
                        },
                      ),
                    );
                  }

                  if (filteredItems.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Text('No items found matching your filters.'),
                      ),
                    );
                  }

                  final item = filteredItems[index - 1];
                  return InventoryItemTile(item: item);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
