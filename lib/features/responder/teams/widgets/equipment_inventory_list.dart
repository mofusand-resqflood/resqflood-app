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

        return Column(
          children: grouped.entries.map((entry) {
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
                      const Icon(Icons.groups, size: 18, color: Colors.blueGrey),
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
                  ...entry.value.map((item) => _buildEquipmentRow(context, item)),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Color _readinessColor(String status) {
    switch (status) {
      case 'ready':
        return Colors.green;
      case 'low_readiness':
        return Colors.orange;
      case 'unready':
        return Colors.red;
      default:
        return Colors.blueGrey;
    }
  }

  String _formatCheckedAt(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.day}/${local.month} $hh:$mm';
  }

  Widget _buildEquipmentRow(BuildContext context, EquipmentItem item) {
    final textTheme = Theme.of(context).textTheme;
    final statusColor = item.isReadyForDeployment ? Colors.green : Colors.red;
    final readinessColor = _readinessColor(item.readinessStatus);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: readinessColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: readinessColor),
                      ),
                      child: Text(
                        item.readinessLabel.toUpperCase(),
                        style: TextStyle(
                          color: readinessColor,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (item.lastReadinessCheckAt != null)
                      Text(
                        'Checked ${_formatCheckedAt(item.lastReadinessCheckAt!)}',
                        style: textTheme.bodySmall?.copyWith(fontSize: 10),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('equipment_checklist_${item.id}'),
                      icon: const Icon(Icons.checklist_rtl, size: 20),
                      tooltip: 'Pre-shift readiness checklist',
                      onPressed: () => _showChecklistDialog(context, item),
                    ),
                    IconButton(
                      key: Key('equipment_edit_${item.id}'),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      tooltip: 'Edit inventory',
                      onPressed: () => _showEditDialog(context, item),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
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

  Future<void> _showChecklistDialog(
      BuildContext context,
      EquipmentItem item,
      ) async {
    bool fuelBatteryOk = item.fuelBatteryOk ?? false;
    bool lifeJacketsOk = item.lifeJacketsOk ?? false;
    bool firstAidOk = item.firstAidOk ?? false;
    bool commsOk = item.commsOk ?? false;
    final notesController = TextEditingController(
      text: item.readinessNotes ?? '',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final previewStatus = EquipmentService.computeReadinessStatus(
              fuelBatteryOk: fuelBatteryOk,
              lifeJacketsOk: lifeJacketsOk,
              firstAidOk: firstAidOk,
              commsOk: commsOk,
            );
            final previewColor = _readinessColor(previewStatus);

            return AlertDialog(
              title: Text('Readiness: ${item.name}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Fuel / Battery OK'),
                      value: fuelBatteryOk,
                      onChanged: (v) =>
                          setDialogState(() => fuelBatteryOk = v ?? false),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Life Jackets OK'),
                      value: lifeJacketsOk,
                      onChanged: (v) =>
                          setDialogState(() => lifeJacketsOk = v ?? false),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('First Aid Kit OK'),
                      value: firstAidOk,
                      onChanged: (v) =>
                          setDialogState(() => firstAidOk = v ?? false),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Comms / Radio OK'),
                      value: commsOk,
                      onChanged: (v) =>
                          setDialogState(() => commsOk = v ?? false),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Status: ${previewStatus.replaceAll('_', ' ').toUpperCase()}',
                      style: TextStyle(
                        color: previewColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: const Key('readiness_save'),
                  onPressed: () async {
                    try {
                      await widget.service.submitReadinessChecklist(
                        equipmentId: item.id,
                        fuelBatteryOk: fuelBatteryOk,
                        lifeJacketsOk: lifeJacketsOk,
                        firstAidOk: firstAidOk,
                        commsOk: commsOk,
                        notes: notesController.text,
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
                  child: const Text('Save Check'),
                ),
              ],
            );
          },
        );
      },
    );

    notesController.dispose();

    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Readiness checklist saved.'),
          backgroundColor: Colors.green,
        ),
      );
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
                    value: isAvailable,
                    onChanged: (val) => setDialogState(() => isAvailable = val),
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