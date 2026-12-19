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

  Color _severityColor(ColorScheme colors) {
    switch (need.severity) {
      case 'critical':
        return colors.errorContainer;
      case 'high':
        return colors.tertiaryContainer;
      case 'moderate':
        return colors.secondaryContainer;
      default:
        return colors.surfaceContainerHighest;
    }
  }

  Color _roadColor(ColorScheme colors) {
    switch (need.roadAccess) {
      case 'blocked':
        return colors.error;
      case 'limited':
        return Colors.orange.shade800;
      default:
        return Colors.green.shade700;
    }
  }

  String _roadLabel() {
    switch (need.roadAccess) {
      case 'blocked':
        return 'Blocked';
      case 'limited':
        return 'Limited';
      default:
        return 'Clear';
    }
  }

  String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final water = need.waterLevelM;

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
                  key: Key('area_need_severity_${need.id}'),
                  label: Text(need.severityLabel),
                  backgroundColor: _severityColor(colors),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              need.zone == null
                  ? need.targetArea
                  : '${need.targetArea} · ${need.zone}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.groups_outlined, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${need.evacueeCount} evacuees · '
                    '${need.householdCount} households',
                    key: Key('area_need_people_${need.id}'),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.water_drop_outlined, size: 18),
                const SizedBox(width: 6),
                Text(
                  water == null
                      ? 'Water level: no recent reading'
                      : 'Water level: ${water.toStringAsFixed(1)} m',
                  key: Key('area_need_water_${need.id}'),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.alt_route, size: 18, color: _roadColor(colors)),
                const SizedBox(width: 6),
                Text(
                  'Road access: ${_roadLabel()}',
                  key: Key('area_need_road_${need.id}'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: _roadColor(colors),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Supply progress', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            for (final item in need.supply) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.category,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    item.hasNeed
                        ? '${_number(item.supplied)} of ${_number(item.needed)}'
                            ' (${item.percent}%)'
                        : 'No need reported',
                    key: Key('supply_text_${need.id}_${item.category}'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                key: Key('supply_bar_${need.id}_${item.category}'),
                value: item.ratio ?? 0,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              need.stockMatchPct == null
                  ? 'Stock match: not available'
                  : 'Stock match: ${need.stockMatchPct}%',
              key: Key('area_need_stock_match_${need.id}'),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: Key('needs_pledge_button_${need.id}'),
                onPressed: onPledge,
                icon: const Icon(Icons.volunteer_activism_outlined),
                label: const Text('Offer Help'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
