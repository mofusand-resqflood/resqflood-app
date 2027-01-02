// ResQFlood | Shelter Manager | Manual household registration (RQF-432)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../models/household.dart';
import '../../../../services/household_service.dart';

class ManualHouseholdForm extends StatefulWidget {
  const ManualHouseholdForm({super.key, required this.service});

  final HouseholdService service;

  static Future<Household?> show(
    BuildContext context,
    HouseholdService service,
  ) {
    return showModalBottomSheet<Household>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ManualHouseholdForm(service: service),
    );
  }

  @override
  State<ManualHouseholdForm> createState() => _ManualHouseholdFormState();
}

class _ManualHouseholdFormState extends State<ManualHouseholdForm> {
  final _people = TextEditingController(text: '1');
  final _elderly = TextEditingController(text: '0');
  final _children = TextEditingController(text: '0');
  final _infants = TextEditingController(text: '0');
  final _disabled = TextEditingController(text: '0');
  final _food = TextEditingController(text: '0');
  final _water = TextEditingController(text: '0');
  final _medical = TextEditingController(text: '0');
  final _medicalNotes = TextEditingController();
  final _dietaryNotes = TextEditingController();

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [
      _people,
      _elderly,
      _children,
      _infants,
      _disabled,
      _food,
      _water,
      _medical,
      _medicalNotes,
      _dietaryNotes,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  int _number(TextEditingController controller) =>
      int.tryParse(controller.text.trim()) ?? -1;

  Widget _numberField(String label, TextEditingController controller) {
    return TextFormField(
      controller: controller,
      enabled: !_saving,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Future<void> _submit() async {
    final people = _number(_people);
    final elderly = _number(_elderly);
    final children = _number(_children);
    final infants = _number(_infants);
    final disabled = _number(_disabled);
    final food = _number(_food);
    final water = _number(_water);
    final medical = _number(_medical);

    String? problem;
    if (people < 1 || people > 10000) {
      problem = 'Enter between 1 and 10000 household members.';
    } else if ([
      elderly,
      children,
      infants,
      disabled,
      food,
      water,
      medical,
    ].any((value) => value < 0 || value > people)) {
      problem =
          'All member and needs counts must be within the household size.';
    } else if (elderly + children + infants > people) {
      problem = 'Elderly, children and infants cannot exceed total members.';
    }

    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final household = await widget.service.createManualHousehold(
        peopleCount: people,
        elderly: elderly,
        children: children,
        infants: infants,
        disabled: disabled,
        foodNeeded: food,
        waterNeeded: water,
        medicalNeeded: medical,
        medicalNotes: _medicalNotes.text.trim(),
        dietaryNotes: _dietaryNotes.text.trim(),
      );

      if (mounted) Navigator.pop(context, household);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Registration failed: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Register household',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const Text(
            'Enter household details. A unique household ID will be generated.',
          ),
          const SizedBox(height: 16),
          _numberField('Total household members', _people),
          const SizedBox(height: 10),
          Text(
            'Member details',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _numberField('Elderly', _elderly)),
              const SizedBox(width: 8),
              Expanded(child: _numberField('Children', _children)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _numberField('Infants', _infants)),
              const SizedBox(width: 8),
              Expanded(
                child: _numberField('Persons with disabilities', _disabled),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Household needs',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _numberField('Food needed', _food)),
              const SizedBox(width: 8),
              Expanded(child: _numberField('Water needed', _water)),
              const SizedBox(width: 8),
              Expanded(child: _numberField('Medical aid', _medical)),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _medicalNotes,
            enabled: !_saving,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Medical notes (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _dietaryNotes,
            enabled: !_saving,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Dietary needs (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _submit,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.person_add_alt_1),
            label: Text(_saving ? 'Registering...' : 'Register and check in'),
          ),
        ],
      ),
    );
  }
}
