// ResQFlood | Shelter Manager | Check-in: Household result (RQF-430)
import 'package:flutter/material.dart';

import '../../../../models/household.dart';

/// Shows the household ID, the resident's name, the members and the alerts.
class HouseholdResultCard extends StatelessWidget {
  const HouseholdResultCard({super.key, required this.household});

  final Household household;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Household ID', style: textTheme.labelLarge),
            Text(
              household.code,
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              household.residentName.isEmpty
                  ? 'Name not provided'
                  : household.residentName,
              key: const Key('household_resident_name'),
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Number of members: ${household.peopleCount}',
              style: textTheme.titleMedium,
            ),
            const Divider(height: 24),
            _CountRow(
              icon: Icons.elderly,
              label: 'Elderly',
              count: household.elderly,
            ),
            _CountRow(
              icon: Icons.person,
              label: 'Adults',
              count: household.adults,
            ),
            _CountRow(
              icon: Icons.child_care,
              label: 'Children',
              count: household.children,
            ),
            _CountRow(
              icon: Icons.baby_changing_station,
              label: 'Infants',
              count: household.infants,
            ),
            const SizedBox(height: 12),
            if (household.hasAlerts)
              _AlertBox(household: household)
            else
              const Text('No special requirements or medical alerts.'),
            if (household.alreadyCheckedIn) ...[
              const SizedBox(height: 12),
              Text(
                'This household is already checked in. '
                'A second check-in is not allowed.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.icon,
    required this.label,
    required this.count,
  });

  final IconData icon;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          Text(
            '$count',
            key: Key('household_count_${label.toLowerCase()}'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

class _AlertBox extends StatelessWidget {
  const _AlertBox({required this.household});

  final Household household;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lines = [
      if (household.medicalNotes.isNotEmpty)
        'Medical: ${household.medicalNotes}',
      if (household.mobilityNotes.isNotEmpty)
        'Mobility: ${household.mobilityNotes}',
      if (household.disabled > 0)
        'People with disabilities: ${household.disabled}',
    ];

    return Container(
      key: const Key('household_alerts'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: colors.onErrorContainer),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.medical_services,
                  size: 20,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Special requirements and medical alerts',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            for (final line in lines) ...[
              const SizedBox(height: 6),
              Text(line),
            ],
          ],
        ),
      ),
    );
  }
}
