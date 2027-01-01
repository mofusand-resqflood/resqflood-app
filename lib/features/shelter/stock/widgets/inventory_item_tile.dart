import 'package:flutter/material.dart';

import '../../../../models/stock_item.dart';
import '../../../../services/stock_service.dart';
import 'quantity_adjuster.dart';

class InventoryItemTile extends StatelessWidget {
  final StockItem item;

  /// RQF-418: tests pass a fake service. In the app this stays null.
  final StockService? stockService;

  const InventoryItemTile({super.key, required this.item, this.stockService});

  /// RQF-418: tap a stock item to change its quantity.
  void _openAdjustSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _StockQuantitySheet(
        item: item,
        service: stockService ?? StockService(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => _openAdjustSheet(context),
        title: Text(
          item.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text('Category: ${item.category}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.isLowStock)
              Container(
                margin: const EdgeInsets.only(right: 12),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red.shade100,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.red),
                ),
                child: const Text(
                  'LOW STOCK',
                  style: TextStyle(
                    color: Colors.red,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${item.quantity} ${item.unit}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: item.isLowStock ? Colors.red : Colors.green.shade700,
                  ),
                ),
                Text(
                  'Min: ${item.minimumThreshold}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            const SizedBox(width: 6),
            const Icon(Icons.edit_outlined, size: 18, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}

/// RQF-418: bottom sheet with the quantity adjuster for one stock item.
class _StockQuantitySheet extends StatefulWidget {
  const _StockQuantitySheet({required this.item, required this.service});

  final StockItem item;
  final StockService service;

  @override
  State<_StockQuantitySheet> createState() => _StockQuantitySheetState();
}

class _StockQuantitySheetState extends State<_StockQuantitySheet> {
  late int _quantity;

  @override
  void initState() {
    super.initState();
    _quantity = widget.item.quantity;
  }

  /// -10 / +10: the database adds the change to the quantity it holds now.
  Future<void> _step(int delta) async {
    final saved = await widget.service.adjustStockQuantity(
      item: widget.item,
      delta: delta,
    );
    if (mounted) setState(() => _quantity = saved);
  }

  /// A typed total.
  Future<void> _set(int newQuantity) async {
    final saved = await widget.service.setStockQuantity(
      item: widget.item,
      newQuantity: newQuantity,
    );
    if (mounted) setState(() => _quantity = saved);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    // The same rule as the tag on the list (quantity below the minimum).
    final isLow = StockItem(
      id: item.id,
      name: item.name,
      category: item.category,
      quantity: _quantity,
      minimumThreshold: item.minimumThreshold,
      unit: item.unit,
    ).isLowStock;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                item.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Category: ${item.category} · Min: ${item.minimumThreshold} ${item.unit}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const SizedBox(height: 16),
              QuantityAdjuster(
                quantity: _quantity,
                unit: item.unit,
                onStep: _step,
                onSet: _set,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (isLow)
                    Container(
                      key: const Key('stock_sheet_low_stock'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.red),
                      ),
                      child: const Text(
                        'LOW STOCK',
                        style: TextStyle(
                          color: Colors.red,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  const Spacer(),
                  Text(
                    'Current: $_quantity ${item.unit}',
                    key: const Key('stock_sheet_current'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
