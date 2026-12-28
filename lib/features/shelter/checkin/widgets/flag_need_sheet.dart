// ResQFlood | Shelter Manager | Check-in: Flag need to Command (RQF-431)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../models/urgent_need.dart';
import '../../../../services/occupancy_service.dart';

/// Sends "Broadcast Urgent Need" to Command. Returns true when it was sent.
class FlagNeedSheet extends StatefulWidget {
  const FlagNeedSheet({super.key, required this.service});

  final OccupancyService service;

  static Future<bool?> show(BuildContext context, OccupancyService service) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FlagNeedSheet(service: service),
    );
  }

  @override
  State<FlagNeedSheet> createState() => _FlagNeedSheetState();
}

class _FlagNeedSheetState extends State<FlagNeedSheet> {
  final _people = TextEditingController();
  final _details = TextEditingController();
  UrgentNeedType? _type;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _people.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final type = _type;
    final peopleText = _people.text.trim();
    final people = int.tryParse(peopleText);

    String? problem;
    if (type == null) {
      problem = 'Choose what is needed.';
    } else if (peopleText.isNotEmpty &&
        (people == null || people < 1 || people > 10000)) {
      problem = 'People affected must be from 1 to 10000.';
    } else if (type == UrgentNeedType.other && _details.text.trim().isEmpty) {
      problem = 'Write what is needed in the details.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      await widget.service.broadcastUrgentNeed(
        type: type!,
        peopleCount: people,
        details: _details.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error is PostgrestException
            ? 'Not sent: ${error.message}'
            : 'We could not confirm that this was sent. Check your '
                  'connection and try again, or call Command.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Flag an urgent need',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          const Text('Command sees this right away, with your shelter name.'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final type in UrgentNeedType.values)
                ChoiceChip(
                  key: Key('need_type_${type.value}'),
                  label: Text(type.label),
                  selected: _type == type,
                  onSelected: _sending
                      ? null
                      : (_) => setState(() => _type = type),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('need_people_field'),
            controller: _people,
            enabled: !_sending,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'People affected (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('need_details_field'),
            controller: _details,
            enabled: !_sending,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Details',
              helperText: 'Do not write names or phone numbers.',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              key: const Key('flag_need_error'),
              style: TextStyle(color: colors.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('broadcast_need_button'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: _sending ? null : _send,
            icon: const Icon(Icons.campaign),
            label: Text(_sending ? 'Sending...' : 'Broadcast Urgent Need'),
          ),
        ],
      ),
    );
  }
}
