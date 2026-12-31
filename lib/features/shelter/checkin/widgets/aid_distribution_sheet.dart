// ResQFlood | Shelter Manager | RQF-440: Aid distribution log sheet
import 'package:flutter/material.dart';

import '../../../../models/stock_item.dart';
import '../../../../services/aid_distribution_service.dart';
import '../../../../services/stock_service.dart';

class AidDistributionSheet extends StatefulWidget {
  const AidDistributionSheet({
    super.key,
    required this.householdCode,
    this.shelterId,
    this.distributionService,
    this.stockService,
  });

  final String householdCode;
  final String? shelterId;
  final AidDistributionService? distributionService;
  final StockService? stockService;

  static Future<bool?> show(
      BuildContext context, {
        required String householdCode,
        String? shelterId,
        AidDistributionService? distributionService,
        StockService? stockService,
      }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AidDistributionSheet(
        householdCode: householdCode,
        shelterId: shelterId,
        distributionService: distributionService,
        stockService: stockService,
      ),
    );
  }

  @override
  State<AidDistributionSheet> createState() => _AidDistributionSheetState();
}

class _AidDistributionSheetState extends State<AidDistributionSheet> {
  late final AidDistributionService _distributions;
  late final StockService _stock;

  final _itemController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _notesController = TextEditingController();

  StockItem? _selectedStockItem;
  bool _submitting = false;
  String? _error;
  late Future<List<AidDistribution>> _historyFuture;

  @override
  void initState() {
    super.initState();
    _stock = widget.stockService ?? StockService();
    _distributions =
        widget.distributionService ?? AidDistributionService(stockService: _stock);
    _historyFuture = _distributions.getRecentForHousehold(widget.householdCode);
  }

  @override
  void dispose() {
    _itemController.dispose();
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _reloadHistory() {
    setState(() {
      _historyFuture = _distributions.getRecentForHousehold(widget.householdCode);
    });
  }

  Future<void> _submit() async {
    final qty = int.tryParse(_quantityController.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _error = 'Enter a valid quantity (1 or more).');
      return;
    }

    final itemName = _selectedStockItem?.name ?? _itemController.text.trim();
    if (itemName.isEmpty) {
      setState(() => _error = 'Select a stock item or enter an item name.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await _distributions.logDistribution(
        householdCode: widget.householdCode,
        itemName: itemName,
        quantity: qty,
        shelterId: widget.shelterId,
        stockItem: _selectedStockItem,
        notes: _notesController.text.trim(),
      );
      if (!mounted) return;
      _itemController.clear();
      _quantityController.text = '1';
      _notesController.clear();
      setState(() => _selectedStockItem = null);
      _reloadHistory();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Logged $qty × $itemName for ${widget.householdCode}.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.day}/${local.month} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.inventory_2_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Aid Distribution · ${widget.householdCode}',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<StockItem>>(
              stream: _stock.getStockStream(),
              builder: (context, snapshot) {
                final items = snapshot.data ?? const <StockItem>[];
                if (items.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<StockItem?>(
                    initialValue: _selectedStockItem,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Deduct from stock (optional)',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<StockItem?>(
                        value: null,
                        child: Text('Custom item (no stock deduction)'),
                      ),
                      for (final item in items)
                        DropdownMenuItem<StockItem?>(
                          value: item,
                          child: Text('${item.name} (${item.quantity} left)'),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedStockItem = value;
                        if (value != null) _itemController.text = value.name;
                      });
                    },
                  ),
                );
              },
            ),
            if (_selectedStockItem == null) ...[
              TextField(
                controller: _itemController,
                decoration: const InputDecoration(
                  labelText: 'Aid item name',
                  hintText: 'e.g. Hygiene kit, Baby formula',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _quantityController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Quantity',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _notesController,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Icon(Icons.add_task),
                label: const Text('Log Aid Handout'),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Recent handouts for ${widget.householdCode}',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            FutureBuilder<List<AidDistribution>>(
              future: _historyFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return const Text('Could not load recent handouts.');
                }
                final history = snapshot.data ?? const <AidDistribution>[];
                if (history.isEmpty) {
                  return const Text('No aid items logged for this household yet.');
                }
                return Column(
                  children: [
                    for (final entry in history)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.check_circle_outline),
                        title: Text('${entry.quantity} × ${entry.itemName}'),
                        subtitle: entry.notes != null && entry.notes!.isNotEmpty
                            ? Text(entry.notes!)
                            : null,
                        trailing: Text(_formatTime(entry.distributedAt)),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}