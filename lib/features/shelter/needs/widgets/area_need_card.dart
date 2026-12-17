// ResQFlood | Shelter Manager | Needs: Area card
import 'package:flutter/material.dart';

import '../../../../models/area_need.dart';

class AreaNeedCard extends StatelessWidget {
  const AreaNeedCard({
    super.key,
    required this.need,
    required this.onPledge,
  });

  final AreaNeed need;
  final VoidCallback onPledge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final qtyText = need.quantityNeeded == need.quantityNeeded.roundToDouble()
        ? need.quantityNeeded.toInt().toString()
        : need.quantityNeeded.toString();

    return Card(
      key: Key('area_need_card_${need.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    need.destinationPps,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  label: Text(need.urgency),
                  backgroundColor: need.urgency == 'Critical'
                      ? colors.errorContainer
                      : colors.secondaryContainer,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${need.targetArea} · ${need.evacueeCount} evacuees',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${need.aidType} (${need.category}) — $qtyText ${need.unit}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              need.accessAdvisory,
              style: theme.textTheme.bodySmall,
            ),
            if (need.recommendedConvoyRequirements.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: need.recommendedConvoyRequirements
                    .map(
                      (req) => Chip(
                        label: Text(req),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: Key('needs_pledge_button_${need.id}'),
                onPressed: onPledge,
                icon: const Icon(Icons.volunteer_activism_outlined),
                label: const Text('Pledge Aid'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}