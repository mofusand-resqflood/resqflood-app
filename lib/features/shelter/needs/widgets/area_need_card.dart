// ResQFlood | Shelter Manager | Needs: Area card
import 'package:flutter/material.dart';

import '../../../../models/area_need.dart';

class AreaNeedCard extends StatelessWidget {
  const AreaNeedCard({
    super.key,
    required this.need,
    required this.onPledge,
    this.pledgedQuantity = 0,
    this.stockMatchPercent = 0,
  });

  final AreaNeed need;
  final VoidCallback onPledge;

  /// Aggregated pledged quantity for this need (from NeedsService).
  final double pledgedQuantity;

  /// Aggregated stock match percentage 0–100 (from NeedsService).
  final int stockMatchPercent;

  double get _supplyProgress {
    if (need.quantityNeeded <= 0) return 0;
    return (pledgedQuantity / need.quantityNeeded).clamp(0.0, 1.0);
  }

  int get _supplyPercent => (_supplyProgress * 100).round();

  double get _remainingQuantity {
    final left = need.quantityNeeded - pledgedQuantity;
    return left < 0 ? 0 : left;
  }

  String get _waterLevelText {
    final water = need.waterLevelMeters;
    if (water != null && water > 0) {
      return '${water.toStringAsFixed(1)}m';
    }
    final match = RegExp(r'(\d+(?:\.\d+)?)\s*m', caseSensitive: false)
        .firstMatch(need.accessAdvisory);
    if (match != null) return '${match.group(1)}m';
    return 'Unknown';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final qtyText = need.quantityNeeded == need.quantityNeeded.roundToDouble()
        ? need.quantityNeeded.toInt().toString()
        : need.quantityNeeded.toString();

    final peopleSummary = [
      if (need.affectedHouseholds > 0)
        '${need.affectedHouseholds} households',
      '${need.evacueeCount} evacuees',
    ].join(' · ');

    return Card(
      key: Key('area_need_card_${need.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: destination PPS + urgency/severity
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
                  backgroundColor: need.urgency.toLowerCase() == 'critical'
                      ? colors.errorContainer
                      : colors.secondaryContainer,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${need.targetArea} · $peopleSummary',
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

            const SizedBox(height: 8),

            // Water level + road accessibility
            Row(
              children: [
                Icon(Icons.water, size: 16, color: Colors.blue.shade700),
                const SizedBox(width: 4),
                Text(
                  'Water: $_waterLevelText',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(width: 12),
                Icon(Icons.directions_car,
                    size: 16, color: Colors.grey.shade700),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    need.accessAdvisory.isEmpty
                        ? 'Road access not reported'
                        : need.accessAdvisory,
                    style: theme.textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Supply progress bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Supply progress', style: theme.textTheme.labelSmall),
                Text(
                  '$_supplyPercent% '
                      '(${_remainingQuantity.toStringAsFixed(0)} ${need.unit} remaining)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: _supplyProgress,
              minHeight: 8,
              borderRadius: BorderRadius.circular(6),
              backgroundColor: Colors.grey.shade200,
              color: _supplyProgress >= 0.8
                  ? Colors.green.shade700
                  : Colors.blue.shade700,
            ),

            const SizedBox(height: 10),

            // Stock match bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Stock match', style: theme.textTheme.labelSmall),
                Text(
                  '$stockMatchPercent%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: stockMatchPercent >= 70
                        ? Colors.green.shade700
                        : Colors.orange.shade800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: (stockMatchPercent / 100).clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
              backgroundColor: Colors.grey.shade200,
              color: stockMatchPercent >= 70
                  ? Colors.green.shade600
                  : Colors.orange.shade700,
            ),

            // Convoy requirements
            if (need.recommendedConvoyRequirements.isNotEmpty) ...[
              const SizedBox(height: 10),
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
                label: const Text('Offer Help'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}