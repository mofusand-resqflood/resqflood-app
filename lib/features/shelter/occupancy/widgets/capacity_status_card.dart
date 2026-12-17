// ResQFlood | Shelter Manager | Occupancy capacity card
import 'package:flutter/material.dart';

class CapacityStatusCard extends StatelessWidget {
  const CapacityStatusCard({
    super.key,
    required this.capacity,
    required this.occupied,
    required this.households,
    required this.shelterStatus,
  });

  final int capacity;
  final int occupied;
  final int households;
  final String shelterStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = capacity - occupied;
    final ratio = capacity <= 0 ? 0.0 : (occupied / capacity).clamp(0.0, 1.0);
    final isFull = remaining <= 0;
    final isNearlyFull = !isFull && ratio >= 0.8;
    final color = isFull
        ? theme.colorScheme.error
        : isNearlyFull
            ? Colors.orange
            : Colors.green;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.people_alt_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Shelter capacity',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  label: Text(shelterStatus.toUpperCase()),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$occupied',
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 6),
                  child: Text(
                    '/ $capacity people',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 12,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: 'Households',
                    value: '$households',
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Available places',
                    value: remaining < 0 ? '0' : '$remaining',
                    valueColor: color,
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Occupancy',
                    value: '${(ratio * 100).round()}%',
                  ),
                ),
              ],
            ),
            if (capacity <= 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Capacity has not been configured for this shelter.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: valueColor,
                fontWeight: FontWeight.bold,
              ),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
