// ResQFlood | First Responder | Teams: Equipment inventory (RQF-380, RQF-390)
import 'package:flutter/material.dart';

import '../../../../models/equipment_item.dart';
import '../../../../services/equipment_service.dart';

class EquipmentInventoryList extends StatefulWidget {
  final EquipmentService service;
  final bool canEdit;

  const EquipmentInventoryList({
    super.key,
    required this.service,
    this.canEdit = false,
  });

  @override
  State<EquipmentInventoryList> createState() => _EquipmentInventoryListState();
}

class _EquipmentInventoryListState extends State<EquipmentInventoryList> {
  // Opened once, so a rebuild of the parent does not restart the stream.
  late Stream<List<EquipmentItem>> _stream = widget.service.watchEquipment();

  @override
  void didUpdateWidget(covariant EquipmentInventoryList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service) {
      _stream = widget.service.watchEquipment();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return StreamBuilder<List<EquipmentItem>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Error loading equipment: ${snapshot.error}',
              style: const TextStyle(color: Colors.red),
            ),
          );
        }

        final items = snapshot.data ?? [];
        if (items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No equipment records found.'),
          );
        }

        // Group by unit/team name
        final grouped = <String, List<EquipmentItem>>{};
        for (final item in items) {
          final unitName = item.teamName ?? 'Unassigned Unit';
          grouped.putIfAbsent(unitName, () => []).add(item);
        }

        final failed = items.where((i) => i.failedReadinessCheck).length;
        final unavailable = items
            .where((i) => !i.failedReadinessCheck && !i.isReadyForDeployment)
            .length;

        return Column(
          children: [
            if (failed + unavailable > 0)
              Card(
                key: const Key('equipment_readiness_warning'),
                color: Colors.orange.shade50,
                child: ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.warning_amber,
                    color: Colors.orange,
                  ),
                  title: Text(
                    '$failed failed readiness check · '
                    '$unavailable unavailable',
                    style: const TextStyle(color: Colors.black87),
                  ),
                ),
              ),
            ...grouped.entries.map((entry) {
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.groups,
                          size: 18,
                          color: Colors.blueGrey,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.key,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    ...entry.value.map(
                      (item) => _buildEquipmentRow(context, item),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildEquipmentRow(BuildContext context, EquipmentItem item) {
    final textTheme = Theme.of(context).textTheme;
    final statusColor = item.isReadyForDeployment ? Colors.green : Colors.red;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: statusColor.withValues(alpha: 0.1),
            child: Icon(
              _categoryIcon(item.category),
              color: statusColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${item.categoryLabel} · Qty: ${item.quantity}',
                  style: textTheme.bodySmall,
                ),
                Text(
                  _readinessText(item),
                  key: Key('equipment_readiness_${item.id}'),
                  style: textTheme.bodySmall?.copyWith(
                    color: _readinessColor(item),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (item.failedReadinessCheck &&
                    (item.readinessNotes ?? '').isNotEmpty)
                  Text(item.readinessNotes!, style: textTheme.bodySmall),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: statusColor),
            ),
            child: Text(
              item.isAvailable ? 'AVAILABLE' : 'UNAVAILABLE',
              style: TextStyle(
                color: statusColor,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (widget.canEdit)
            IconButton(
              key: Key('equipment_checklist_${item.id}'),
              icon: const Icon(Icons.checklist, size: 20),
              tooltip: 'Pre-shift readiness check',
              visualDensity: VisualDensity.compact,
              onPressed: () => _openChecklist(context, item),
            ),
          if (widget.canEdit)
            IconButton(
              visualDensity: VisualDensity.compact,
              key: Key('equipment_edit_${item.id}'),
              icon: const Icon(Icons.edit_outlined, size: 20),
              tooltip: 'Edit inventory',
              onPressed: () => _showEditDialog(context, item),
            ),
        ],
      ),
    );
  }

  Color _readinessColor(EquipmentItem item) {
    switch (item.readinessStatus) {
      case 'ready':
        return Colors.green.shade700;
      case 'low_readiness':
        return Colors.orange.shade800;
      case 'unready':
        return Colors.red;
      default:
        return Colors.blueGrey;
    }
  }

  String _readinessText(EquipmentItem item) {
    final at = item.lastReadinessCheckAt?.toLocal();
    if (at == null) return item.readinessLabel;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${item.readinessLabel} · checked ${two(at.day)}/${two(at.month)} '
        '${two(at.hour)}:${two(at.minute)}';
  }

  Future<void> _openChecklist(BuildContext context, EquipmentItem item) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ReadinessDialog(service: widget.service, item: item),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Readiness checklist saved.'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'boat':
        return Icons.directions_boat;
      case '4wd_truck':
        return Icons.local_shipping;
      case 'life_jackets':
        return Icons.safety_check;
      case 'medical_kit':
        return Icons.medical_services;
      default:
        return Icons.inventory_2;
    }
  }

  Future<void> _showEditDialog(BuildContext context, EquipmentItem item) async {
    int quantity = item.quantity;
    bool isAvailable = item.isAvailable;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Update ${item.name}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Quantity'),
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: quantity > 0
                                ? () => setDialogState(() => quantity--)
                                : null,
                          ),
                          Text(
                            '$quantity',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            key: const Key('equipment_qty_plus'),
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: quantity < 999
                                ? () => setDialogState(() => quantity++)
                                : null,
                          ),
                        ],
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available for deployment'),
                    subtitle: item.failedReadinessCheck
                        ? const Text('Pass the readiness check first.')
                        : null,
                    value: isAvailable,
                    onChanged: item.failedReadinessCheck
                        ? null
                        : (val) => setDialogState(() => isAvailable = val),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: const Key('equipment_save'),
                  onPressed: () async {
                    try {
                      await widget.service.updateEquipment(
                        equipmentId: item.id,
                        quantity: quantity,
                        isAvailable: isAvailable,
                      );
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, true);
                      }
                    } catch (e) {
                      if (dialogContext.mounted) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(
                            content: Text('$e'.replaceAll('Exception: ', '')),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inventory updated.'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }
}

/// RQF-390: the pre-shift check of one item. Every shift starts unticked, so
/// an old answer is never saved again by mistake.
class _ReadinessDialog extends StatefulWidget {
  const _ReadinessDialog({required this.service, required this.item});

  final EquipmentService service;
  final EquipmentItem item;

  @override
  State<_ReadinessDialog> createState() => _ReadinessDialogState();
}

class _ReadinessDialogState extends State<_ReadinessDialog> {
  final _notes = TextEditingController();
  bool _fuel = false;
  bool _jackets = false;
  bool _firstAid = false;
  bool _comms = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.submitReadinessChecklist(
        item: widget.item,
        fuelBatteryOk: _fuel,
        lifeJacketsOk: _jackets,
        firstAidOk: _firstAid,
        commsOk: _comms,
        notes: _notes.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e'.replaceAll('Exception: ', '');
      });
    }
  }

  Widget _check(
    String key,
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return CheckboxListTile(
      key: Key(key),
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: value,
      onChanged: _saving ? null : (v) => setState(() => onChanged(v ?? false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = EquipmentService.computeReadinessStatus(
      fuelBatteryOk: _fuel,
      lifeJacketsOk: _jackets,
      firstAidOk: _firstAid,
      commsOk: _comms,
    );

    return AlertDialog(
      title: Text('Readiness: ${widget.item.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _check('check_fuel', 'Fuel / battery OK', _fuel, (v) => _fuel = v),
            _check(
              'check_jackets',
              'Life jackets OK',
              _jackets,
              (v) => _jackets = v,
            ),
            _check(
              'check_first_aid',
              'First-aid kit OK',
              _firstAid,
              (v) => _firstAid = v,
            ),
            _check(
              'check_comms',
              'Comms / radio OK',
              _comms,
              (v) => _comms = v,
            ),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (what is missing or broken)',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              status == 'ready'
                  ? 'Result: ready for duty'
                  : 'Result: not ready. It will be marked unavailable.',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('readiness_save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save check'),
        ),
      ],
    );
  }
}
