// ResQFlood | Shelter Manager | Pledge: New Aid Pledge form
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/aid_pledge.dart';
import '../../../services/pledge_overlap_service.dart';
import '../../../services/pledge_service.dart';
import 'widgets/overlap_check_card.dart';

/// Modal bottom sheet allowing a shelter manager to register a new aid pledge
/// with status `Offered` (RQF-427).
class NewAidPledgeSheet extends StatefulWidget {
  const NewAidPledgeSheet({
    super.key,
    this.prefill,
    this.pledgeService,
    this.onCreated,
    this.overlapService,
  });

  final AidPledgePrefill? prefill;
  final PledgeService? pledgeService;

  /// Tests pass a fake. The app uses the real overlap check.
  final PledgeOverlapService? overlapService;
  final ValueChanged<AidPledge>? onCreated;

  static Future<AidPledge?> show(
    BuildContext context, {
    AidPledgePrefill? prefill,
    PledgeService? pledgeService,
    ValueChanged<AidPledge>? onCreated,
    PledgeOverlapService? overlapService,
  }) {
    return showModalBottomSheet<AidPledge>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => NewAidPledgeSheet(
        prefill: prefill,
        pledgeService: pledgeService,
        onCreated: onCreated,
        overlapService: overlapService,
      ),
    );
  }

  @override
  State<NewAidPledgeSheet> createState() => _NewAidPledgeSheetState();
}

class _NewAidPledgeSheetState extends State<NewAidPledgeSheet> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _aidTypeController;
  late final TextEditingController _quantityController;
  late final TextEditingController _targetAreaController;
  late final TextEditingController _destinationPpsController;
  late final TextEditingController _notesController;

  late String _selectedCategory;
  late String _selectedUnit;
  late DateTime _deliveryTime;
  late Set<String> _selectedConvoyReqs;

  bool _submitting = false;
  String? _submitError;
  late final PledgeOverlapService _overlapService =
      widget.overlapService ?? PledgeOverlapService();

  PledgeService get _service => widget.pledgeService ?? PledgeService.instance;

  @override
  void initState() {
    super.initState();
    final pre = widget.prefill;

    _aidTypeController = TextEditingController(text: pre?.aidType ?? '');
    _quantityController = TextEditingController(
      text: pre?.quantity != null ? _formatQuantity(pre!.quantity!) : '',
    );
    _targetAreaController = TextEditingController(text: pre?.targetArea ?? '');
    _destinationPpsController = TextEditingController(
      text: pre?.destinationPps ?? '',
    );
    _notesController = TextEditingController(text: pre?.notes ?? '');

    _selectedCategory =
        (pre?.category != null && AidPledge.categories.contains(pre!.category))
        ? pre.category!
        : AidPledge.defaultCategory;

    _selectedUnit = (pre?.unit != null && AidPledge.units.contains(pre!.unit))
        ? pre.unit!
        : AidPledge.defaultUnit;

    _deliveryTime =
        pre?.deliveryTime ?? DateTime.now().add(const Duration(hours: 2));

    _selectedConvoyReqs = {
      ...?pre?.convoyRequirements.where(
        AidPledge.supportedConvoyRequirements.contains,
      ),
    };
  }

  String _formatQuantity(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  @override
  void dispose() {
    _aidTypeController.dispose();
    _quantityController.dispose();
    _targetAreaController.dispose();
    _destinationPpsController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDeliveryTime() async {
    final now = DateTime.now();
    final initialDate = _deliveryTime.isBefore(now) ? now : _deliveryTime;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_deliveryTime),
    );
    if (pickedTime == null || !mounted) return;

    setState(() {
      _deliveryTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitError = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final quantity = double.parse(_quantityController.text.trim());
    final draft = AidPledge(
      aidType: _aidTypeController.text.trim(),
      category: _selectedCategory,
      quantity: quantity,
      unit: _selectedUnit,
      targetArea: _targetAreaController.text.trim(),
      destinationPps: _destinationPpsController.text.trim(),
      deliveryTime: _deliveryTime,
      convoyRequirements: AidPledge.supportedConvoyRequirements
          .where(_selectedConvoyReqs.contains)
          .toList(),
      notes: _notesController.text.trim(),
      status: AidPledge.statusOffered,
    );

    setState(() => _submitting = true);

    try {
      final created = await _service.create(draft);
      if (!mounted) return;
      widget.onCreated?.call(created);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Aid pledge registered: ${created.aidType} (${created.status})',
          ),
        ),
      );
      Navigator.of(context).pop(created);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final formattedDelivery = DateFormat('EEE, d MMM · h:mm a')
        .format(_deliveryTime);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          key: const Key('new_aid_pledge_scroll'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.volunteer_activism, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Register New Aid Pledge',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  Chip(
                    key: const Key('pledge_status_badge'),
                    label: const Text(AidPledge.statusOffered),
                    backgroundColor: colors.primaryContainer,
                    labelStyle: TextStyle(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              if (widget.prefill?.sourceLabel != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    key: const Key('pledge_prefill_source_chip'),
                    avatar: const Icon(Icons.auto_awesome, size: 16),
                    label: Text(
                      'Pre-filled from ${widget.prefill!.sourceLabel}',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 1. Aid Type
              TextFormField(
                key: const Key('pledge_aid_type_field'),
                controller: _aidTypeController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Aid Type *',
                  hintText: 'e.g. Bottled Water (1.5L), Ready-to-Eat Meals',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter the aid type.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // 2. Category
              DropdownButtonFormField<String>(
                key: const Key('pledge_category_field'),
                initialValue: _selectedCategory,
                decoration: const InputDecoration(
                  labelText: 'Category *',
                  border: OutlineInputBorder(),
                ),
                items: AidPledge.categories
                    .map(
                      (cat) => DropdownMenuItem<String>(
                        value: cat,
                        child: Text(cat),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedCategory = value);
                  }
                },
              ),
              const SizedBox(height: 14),

              // 3 & 4. Quantity + Unit
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const Key('pledge_quantity_field'),
                      controller: _quantityController,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Quantity *',
                        hintText: 'e.g. 200',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final parsed = double.tryParse((value ?? '').trim());
                        if (parsed == null || parsed <= 0) {
                          return 'Enter a quantity > 0.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      key: const Key('pledge_unit_field'),
                      initialValue: _selectedUnit,
                      decoration: const InputDecoration(
                        labelText: 'Unit *',
                        border: OutlineInputBorder(),
                      ),
                      items: AidPledge.units
                          .map(
                            (unit) => DropdownMenuItem<String>(
                              value: unit,
                              child: Text(unit),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedUnit = value);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 5. Target Area
              TextFormField(
                key: const Key('pledge_target_area_field'),
                controller: _targetAreaController,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Target Area *',
                  hintText: 'e.g. Shah Alam, Selangor',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter the target area.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // 6. Destination PPS
              TextFormField(
                key: const Key('pledge_destination_pps_field'),
                controller: _destinationPpsController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Destination PPS *',
                  hintText: 'e.g. SMK Shah Alam Shelter',
                  prefixIcon: Icon(Icons.home_work_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter the destination PPS.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // 7. Delivery Time
              InkWell(
                key: const Key('pledge_delivery_time_field'),
                onTap: _pickDeliveryTime,
                borderRadius: BorderRadius.circular(8),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Delivery Time *',
                    prefixIcon: Icon(Icons.schedule),
                    border: OutlineInputBorder(),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formattedDelivery, style: theme.textTheme.bodyLarge),
                      const Icon(Icons.edit_calendar_outlined, size: 20),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 8. Convoy Requirements
              Text('Convoy Requirements', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    key: const Key('pledge_convoy_4wd_chip'),
                    avatar: const Icon(
                      Icons.directions_car_filled_outlined,
                      size: 18,
                    ),
                    label: const Text(AidPledge.convoy4wdHighClearance),
                    selected: _selectedConvoyReqs.contains(
                      AidPledge.convoy4wdHighClearance,
                    ),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedConvoyReqs.add(
                            AidPledge.convoy4wdHighClearance,
                          );
                        } else {
                          _selectedConvoyReqs.remove(
                            AidPledge.convoy4wdHighClearance,
                          );
                        }
                      });
                    },
                  ),
                  FilterChip(
                    key: const Key('pledge_convoy_waterproof_chip'),
                    avatar: const Icon(Icons.water_drop_outlined, size: 18),
                    label: const Text(AidPledge.convoyWaterproofWrap),
                    selected: _selectedConvoyReqs.contains(
                      AidPledge.convoyWaterproofWrap,
                    ),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedConvoyReqs.add(
                            AidPledge.convoyWaterproofWrap,
                          );
                        } else {
                          _selectedConvoyReqs.remove(
                            AidPledge.convoyWaterproofWrap,
                          );
                        }
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 9. Notes
              TextFormField(
                key: const Key('pledge_notes_field'),
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  hintText: 'Handling instructions, staging bay, or contact...',
                  border: OutlineInputBorder(),
                ),
              ),

              // RQF-428: advice only. It never stops the manager from submitting.
              OverlapCheckCard(
                sector: _targetAreaController.text,
                category: _selectedCategory,
                itemName: _aidTypeController.text,
                quantity: double.tryParse(_quantityController.text.trim()),
                unit: _selectedUnit,
                service: _overlapService,
              ),

              if (_submitError != null) ...[
                const SizedBox(height: 12),
                Text(_submitError!, style: TextStyle(color: colors.error)),
              ],

              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('pledge_submit_button'),
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _submitting ? 'Registering Pledge...' : 'Register Aid Pledge',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
