// ResQFlood | Shelter Manager | Stock: Emergency Restock Sheet (RQF-419)
import 'package:flutter/material.dart';

import '../../../../services/stock_forecast_service.dart';

class EmergencyRestockSheet extends StatefulWidget {
  const EmergencyRestockSheet({
    super.key,
    required this.forecast,
    required this.service,
  });

  final StockForecast forecast;
  final StockForecastService service;

  static Future<bool?> show(
    BuildContext context, {
    required StockForecast forecast,
    required StockForecastService service,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          EmergencyRestockSheet(forecast: forecast, service: service),
    );
  }

  @override
  State<EmergencyRestockSheet> createState() => _EmergencyRestockSheetState();
}

class _EmergencyRestockSheetState extends State<EmergencyRestockSheet> {
  late final TextEditingController _qtyController;
  late final TextEditingController _supplierController;
  late final TextEditingController _notesController;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final suggested = widget.forecast.suggestedRestockQuantity();
    _qtyController = TextEditingController(text: suggested.toStringAsFixed(0));
    _supplierController = TextEditingController();
    _notesController = TextEditingController(
      text:
          'Emergency restock for ${widget.forecast.name} '
          '(${widget.forecast.hoursLeft?.toStringAsFixed(1) ?? '?'}h left).',
    );
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _supplierController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _dispatch() async {
    // Take these before any await, because the sheet is closed afterwards.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final qty = double.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Enter a valid quantity.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await widget.service.dispatchEmergencyRestockOrder(
        forecast: widget.forecast,
        quantity: qty,
        unit: widget.forecast.unit,
        supplierContact: _supplierController.text.trim(),
        notes: _notesController.text.trim(),
      );

      navigator.pop(true);
      // Assumption to confirm: nobody is contacted automatically yet.
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Emergency restock order saved. Command and the supplier are not '
            'contacted automatically yet, so please call them.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not save the order. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.forecast;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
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
                'Dispatch Emergency Restock Order',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${f.name} · ${f.quantity.toStringAsFixed(0)} ${f.unit} left · '
                '${f.burnRatePerHour.toStringAsFixed(2)} ${f.unit}/h · '
                '${f.hoursLeft?.toStringAsFixed(1) ?? '?'}h left',
                style: textTheme.bodySmall?.copyWith(color: Colors.grey),
              ),
              const SizedBox(height: 16),

              TextField(
                key: const Key('restock_qty_field'),
                controller: _qtyController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Quantity to order (${f.unit})',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                key: const Key('restock_supplier_field'),
                controller: _supplierController,
                decoration: const InputDecoration(
                  labelText: 'Supplier contact (phone / email)',
                  hintText: 'Saved with the order. Not sent automatically yet.',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                key: const Key('restock_notes_field'),
                controller: _notesController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  key: const Key('restock_dispatch_button'),
                  onPressed: _isSubmitting ? null : _dispatch,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.local_shipping_outlined),
                  label: Text(
                    _isSubmitting
                        ? 'Dispatching...'
                        : 'Dispatch Emergency Restock Order',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
