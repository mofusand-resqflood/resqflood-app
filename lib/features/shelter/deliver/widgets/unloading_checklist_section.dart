// ResQFlood | Shelter Manager | Deliver: unloading checklist (RQF-438)
import 'package:flutter/material.dart';

import '../../../../models/convoy_cargo_item.dart';
import '../../../../services/convoy_service.dart';

class UnloadingChecklistSection extends StatefulWidget {
  const UnloadingChecklistSection({
    super.key,
    required this.convoyId,
    this.service,
  });

  final String convoyId;

  /// Tests pass their own service. The app uses the real one.
  final ConvoyService? service;

  @override
  State<UnloadingChecklistSection> createState() =>
      _UnloadingChecklistSectionState();
}

class _UnloadingChecklistSectionState extends State<UnloadingChecklistSection> {
  late final ConvoyService _service = widget.service ?? ConvoyService();

  // Created once, so the lists do not restart when this card rebuilds.
  late final Stream<List<ConvoyCargoItem>> _cargoStream = _safe(
    () => _service.watchConvoyCargo(widget.convoyId),
    const <ConvoyCargoItem>[],
  );
  late final Stream<UnloadingChecklist?> _checklistStream = _safe(
    () => _service.watchUnloadingChecklist(widget.convoyId),
    null,
  );

  /// Supabase is not started in widget tests: show an empty list instead of
  /// failing.
  static Stream<T> _safe<T>(Stream<T> Function() open, T empty) {
    try {
      return open();
    } catch (_) {
      return Stream<T>.value(empty);
    }
  }

  final TextEditingController _notesController = TextEditingController();
  bool _confirming = false;
  String? _error;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() {
      _confirming = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _service.confirmUnloadingChecklist(
        convoyId: widget.convoyId,
        generalNotes: _notesController.text.trim(),
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Unloading checklist confirmed. Proof of delivery can now be signed.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ConvoyCargoItem>>(
      stream: _cargoStream,
      builder: (context, cargoSnap) {
        return StreamBuilder<UnloadingChecklist?>(
          stream: _checklistStream,
          builder: (context, checklistSnap) {
            final items = cargoSnap.data ?? const <ConvoyCargoItem>[];
            final checklist = checklistSnap.data;
            final complete = checklist?.isComplete == true;
            final checkedCount = items.where((i) => i.isChecked).length;
            final allChecked = ConvoyCargoItem.allChecked(items);
            final canConfirm = !complete && !_confirming && allChecked;
            final discrepancyCount = items
                .where((i) => i.hasDiscrepancy)
                .length;

            return Container(
              key: const Key('unloading_checklist_section'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5EAF0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.fact_check_outlined,
                        color: Color(0xFF0A3D8A),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Unloading Checklist',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0A3D8A),
                          ),
                        ),
                      ),
                      if (complete)
                        Container(
                          key: const Key('checklist_confirmed_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green.shade300),
                          ),
                          child: const Text(
                            'CONFIRMED',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Check each item, record received/damaged/missing quantities and storage notes, then confirm before signing POD.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 12),
                  if (items.isEmpty)
                    Text(
                      'No cargo manifest for this convoy yet.',
                      style: TextStyle(color: Colors.grey.shade600),
                    )
                  else ...[
                    Row(
                      children: [
                        Text(
                          '$checkedCount of ${items.length} items checked',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (discrepancyCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.orange.shade300),
                            ),
                            child: Text(
                              '$discrepancyCount discrepancy item(s)',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.orange.shade900,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...items.map(
                      (cargo) => _CargoChecklistTile(
                        cargo: cargo,
                        disabled: complete || _confirming,
                        service: _service,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _notesController,
                      enabled: !complete && !_confirming,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'General discrepancy / handover note',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: const TextStyle(color: Colors.red)),
                    ],
                    const SizedBox(height: 12),
                    if (!complete && !allChecked)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Check every item to enable confirmation.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade800,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton.icon(
                        key: const Key('confirm_unloading_checklist_button'),
                        onPressed: canConfirm ? _confirm : null,
                        icon: _confirming
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.verified_outlined),
                        label: Text(
                          complete
                              ? 'Checklist confirmed'
                              : _confirming
                              ? 'Confirming...'
                              : 'Confirm Unloading Checklist',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF147D70),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _CargoChecklistTile extends StatelessWidget {
  const _CargoChecklistTile({
    required this.cargo,
    required this.disabled,
    required this.service,
  });

  final ConvoyCargoItem cargo;
  final bool disabled;
  final ConvoyService service;

  Future<void> _toggleChecked(BuildContext context, bool checked) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await service.updateCargoItem(
        cargoItemId: cargo.id,
        isChecked: checked,
        receivedQuantity: checked && cargo.receivedQuantity == null
            ? cargo.effectiveReceived
            : null,
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _openAdjustSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CargoAdjustSheet(cargo: cargo, service: service),
    );
  }

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final expectedText = _fmt(cargo.expectedQuantity);
    final receivedText = _fmt(cargo.effectiveReceived);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cargo.hasDiscrepancy
            ? Colors.orange.shade50
            : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: cargo.hasDiscrepancy
              ? Colors.orange.shade300
              : Colors.grey.shade200,
        ),
      ),
      child: Row(
        children: [
          Checkbox(
            key: Key('cargo_check_${cargo.id}'),
            value: cargo.isChecked,
            onChanged: disabled
                ? null
                : (v) => _toggleChecked(context, v == true),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cargo.itemName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Expected: $expectedText ${cargo.unit} · Received: $receivedText ${cargo.unit}'
                  '${cargo.damagedQuantity > 0 ? ' · Damaged: ${_fmt(cargo.damagedQuantity)}' : ''}'
                  '${cargo.missingQuantity > 0 ? ' · Missing: ${_fmt(cargo.missingQuantity)}' : ''}',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                ),
                if ((cargo.storageNote ?? '').trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Note: ${cargo.storageNote}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            key: Key('cargo_edit_${cargo.id}'),
            tooltip: 'Edit quantities / notes',
            onPressed: disabled ? null : () => _openAdjustSheet(context),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
        ],
      ),
    );
  }
}

class _CargoAdjustSheet extends StatefulWidget {
  const _CargoAdjustSheet({required this.cargo, required this.service});

  final ConvoyCargoItem cargo;
  final ConvoyService service;

  @override
  State<_CargoAdjustSheet> createState() => _CargoAdjustSheetState();
}

class _CargoAdjustSheetState extends State<_CargoAdjustSheet> {
  late final TextEditingController _receivedController;
  late final TextEditingController _damagedController;
  late final TextEditingController _missingController;
  late final TextEditingController _noteController;
  bool _saving = false;
  String? _error;

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    _receivedController = TextEditingController(
      text: _fmt(widget.cargo.effectiveReceived),
    );
    _damagedController = TextEditingController(
      text: _fmt(widget.cargo.damagedQuantity),
    );
    _missingController = TextEditingController(
      text: _fmt(widget.cargo.missingQuantity),
    );
    _noteController = TextEditingController(
      text: widget.cargo.storageNote ?? '',
    );
  }

  @override
  void dispose() {
    _receivedController.dispose();
    _damagedController.dispose();
    _missingController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final received = double.tryParse(_receivedController.text.trim());
    final damaged = double.tryParse(_damagedController.text.trim()) ?? 0;
    final missing = double.tryParse(_missingController.text.trim()) ?? 0;

    final problem = ConvoyCargoItem.checkQuantities(
      received: received,
      damaged: damaged,
      missing: missing,
      expected: widget.cargo.expectedQuantity,
    );
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.updateCargoItem(
        cargoItemId: widget.cargo.id,
        receivedQuantity: received,
        damagedQuantity: damaged,
        missingQuantity: missing,
        storageNote: _noteController.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                widget.cargo.itemName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Expected: ${_fmt(widget.cargo.expectedQuantity)} ${widget.cargo.unit}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('cargo_received_field'),
                      controller: _receivedController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Received (${widget.cargo.unit})',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('cargo_damaged_field'),
                      controller: _damagedController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Damaged',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('cargo_missing_field'),
                      controller: _missingController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Missing',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('cargo_note_field'),
                controller: _noteController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Storage note',
                  hintText: 'e.g. keep dry, stacked on pallet',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('cargo_save_button'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving...' : 'Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
