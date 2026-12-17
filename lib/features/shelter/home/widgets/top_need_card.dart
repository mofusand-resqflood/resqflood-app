// ResQFlood | Shelter Manager | Home: AI top need now
import 'package:flutter/material.dart';

import '../../../../models/area_need.dart';
import '../../../../services/needs_service.dart';
import '../../../../services/pledge_service.dart';
import '../../pledge/new_aid_pledge_sheet.dart';

class TopNeedCard extends StatelessWidget {
  const TopNeedCard({
    super.key,
    this.topNeed = NeedsService.topUrgentNeed,
    this.pledgeService,
  });

  final AreaNeed topNeed;
  final PledgeService? pledgeService;

  Future<void> _openPrefilledPledge(BuildContext context) async {
    await NewAidPledgeSheet.show(
      context,
      prefill: topNeed.toPledgePrefill(sourceLabel: 'Home Top Need'),
      pledgeService: pledgeService,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final qtyText = topNeed.quantityNeeded == topNeed.quantityNeeded.roundToDouble()
        ? topNeed.quantityNeeded.toInt().toString()
        : topNeed.quantityNeeded.toString();

    return Card(
      key: const Key('home_top_need_card'),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.priority_high_rounded, color: colors.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Top Priority Need',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  label: Text(topNeed.urgency),
                  backgroundColor: colors.errorContainer,
                  labelStyle: TextStyle(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${topNeed.aidType} · $qtyText ${topNeed.unit}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${topNeed.destinationPps} (${topNeed.targetArea})',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              topNeed.accessAdvisory,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                key: const Key('home_top_need_pledge_button'),
                onPressed: () => _openPrefilledPledge(context),
                icon: const Icon(Icons.volunteer_activism_outlined),
                label: const Text('Pledge Now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}