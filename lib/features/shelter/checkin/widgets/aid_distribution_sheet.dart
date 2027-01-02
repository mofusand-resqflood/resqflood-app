import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:resqflood_app/models/stock_item.dart';
import 'package:resqflood_app/services/aid_distribution_service.dart';
import 'package:resqflood_app/services/stock_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

class AidDistributionSheet extends StatefulWidget {
  const AidDistributionSheet({
    super.key,
    required this.householdCode,
    this.distributionService,
    this.stockService,
  });

  final String householdCode;
  final AidDistributionService? distributionService;
  final StockService? stockService;

  static Future<void> show(
    BuildContext context, {
    required String householdCode,
    AidDistributionService? distributionService,
    StockService? stockService,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AidDistributionSheet(
        householdCode: householdCode,
        distributionService: distributionService,
        stockService: stockService,
      ),
    );
  }

  @override
  State<AidDistributionSheet> createState() => _AidDistributionSheetState();
}

class _AidDistributionSheetState extends State<AidDistributionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _itemNameController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _notesController = TextEditingController();

  late final AidDistributionService _aidService;
  late final StockService _stockService;
  StreamSubscription<List<StockItem>>? _stockSubscription;

  String? _selectedStockItemId;
  List<StockItem> _stockItems = [];
  List<AidDistribution> _recentHandouts = [];

  bool _isLoadingStock = true;
  bool _isLoadingHistory = true;
  bool _isSubmitting = false;
  String? _historyError;
  String? _submitError;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _aidService = widget.distributionService ?? AidDistributionService();
    _stockService = widget.stockService ?? StockService();
    _subscribeToStock();
    _loadRecentHandouts();
  }

  @override
  void dispose() {
    _stockSubscription?.cancel();
    _itemNameController.dispose();
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _subscribeToStock() {
    _stockSubscription = _stockService.getStockStream().listen(
      (items) {
        if (!mounted) return;
        setState(() {
          _stockItems = items;
          if (_selectedStockItemId != null &&
              !_stockItems.any((s) => s.id == _selectedStockItemId)) {
            _selectedStockItemId = null;
          }
          _isLoadingStock = false;
        });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _stockItems = [];
          _selectedStockItemId = null;
          _isLoadingStock = false;
        });
      },
    );
  }

  Future<void> _loadRecentHandouts() async {
    if (!mounted) return;
    setState(() {
      _isLoadingHistory = true;
      _historyError = null;
    });
    try {
      final handouts = await _aidService.getRecentForHousehold(
        widget.householdCode,
      );
      if (!mounted) return;
      setState(() {
        _recentHandouts = handouts;
        _isLoadingHistory = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyError = 'Could not load recent handouts.';
        _isLoadingHistory = false;
      });
    }
  }

  StockItem? get _selectedStockItem {
    if (_selectedStockItemId == null) return null;
    for (final item in _stockItems) {
      if (item.id == _selectedStockItemId) return item;
    }
    return null;
  }

  void _onStockItemChanged(String? newId) {
    setState(() {
      _selectedStockItemId = newId;
      final selected = _selectedStockItem;
      if (selected != null) {
        _itemNameController.text = selected.name;
      } else {
        _itemNameController.clear();
      }
      _submitError = null;
    });
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final selectedItem = _selectedStockItem;
    final quantity = int.tryParse(_quantityController.text.trim()) ?? 0;
    final itemName = _itemNameController.text.trim();
    final notes = _notesController.text.trim();

    if (selectedItem != null && quantity > selectedItem.quantity) {
      setState(() {
        _submitError =
            'Only ${selectedItem.quantity} left in stock for ${selectedItem.name}.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
      _successMessage = null;
    });

    try {
      final created = await _aidService.logDistribution(
        householdCode: widget.householdCode,
        itemName: itemName,
        quantity: quantity,
        stockItem: selectedItem,
        notes: notes.isEmpty ? null : notes,
      );

      if (!mounted) return;
      setState(() {
        _recentHandouts = [created, ..._recentHandouts];
        _selectedStockItemId = null;
        _itemNameController.clear();
        _quantityController.text = '1';
        _notesController.clear();
        _isSubmitting = false;
        _successMessage = 'Logged $quantity × ${created.itemName}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // The database message says why, for example not enough stock.
        _submitError = e is PostgrestException
            ? e.message
            : 'Failed to log handout. Please try again.';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final safeDropdownValue =
        (_selectedStockItemId != null &&
            _stockItems.any((item) => item.id == _selectedStockItemId))
        ? _selectedStockItemId
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  const Icon(Icons.inventory_2_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Aid Distribution · ${widget.householdCode}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Recent handouts
              Text(
                'Recent handouts for ${widget.householdCode}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),

              if (_isLoadingHistory)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_historyError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _historyError!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                )
              else if (_recentHandouts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No aid items logged for this household yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _recentHandouts.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final handout = _recentHandouts[index];
                      final formattedDate = DateFormat('dd/MM HH:mm')
                          .format(handout.distributedAt.toLocal());
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.check_circle_outline,
                          size: 20,
                        ),
                        title: Text(
                          '${handout.quantity} × ${handout.itemName}',
                        ),
                        subtitle:
                            (handout.notes != null &&
                                handout.notes!.trim().isNotEmpty)
                            ? Text(handout.notes!)
                            : null,
                        trailing: Text(
                          formattedDate,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 16),

              // Stock item dropdown (keyed by String? id)
              DropdownButtonFormField<String?>(
                initialValue: safeDropdownValue,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Deduct from stock (optional)',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Custom item (no stock deduction)'),
                  ),
                  ..._stockItems.map(
                    (item) => DropdownMenuItem<String?>(
                      value: item.id,
                      child: Text(
                        '${item.name} (${item.quantity} left)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: _isLoadingStock || _isSubmitting
                    ? null
                    : _onStockItemChanged,
              ),
              const SizedBox(height: 12),

              // Item name
              TextFormField(
                controller: _itemNameController,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(
                  labelText: 'Aid item name',
                  hintText: 'e.g. Hygiene kit, Baby formula',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter an item name.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Quantity + Notes
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 100,
                    child: TextFormField(
                      controller: _quantityController,
                      enabled: !_isSubmitting,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Quantity',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final qty = int.tryParse((value ?? '').trim());
                        if (qty == null || qty <= 0) {
                          return 'Enter a valid quantity (1 or more).';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _notesController,
                      enabled: !_isSubmitting,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),

              if (_successMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _successMessage!,
                  style: TextStyle(color: theme.colorScheme.primary),
                ),
              ],

              if (_submitError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _submitError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),

              // Submit button
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _handleSubmit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.playlist_add_check),
                label: Text(_isSubmitting ? 'Logging...' : 'Log Aid Handout'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
