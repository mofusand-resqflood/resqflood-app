// ResQFlood | First Responder | Reports: Flooded Roads Summary (RQF-341)
import 'package:flutter/material.dart';

import '../../../../services/analytics_service.dart';

/// Active and reopened flooded roads, and how long roads take to reopen.
class FloodedRoadStatsCard extends StatelessWidget {
  const FloodedRoadStatsCard({
    super.key,
    required this.stats,
    required this.onInclude,
    this.loading = false,
    this.onRetry,
  });

  /// Null while loading or when the figures are not available.
  final FloodedRoadStats? stats;
  final bool loading;
  final VoidCallback? onRetry;

  /// "Include in Shift Briefing".
  final ValueChanged<FloodedRoadStats> onInclude;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('flooded_road_stats_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Flooded Roads Summary',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            ..._content(theme),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(ThemeData theme) {
    final figures = stats;
    if (loading) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (figures == null) {
      return [
        const Text('Flooded road figures are not available right now.'),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ];
    }
    return [
      if (figures.isEmpty)
        const Text('No flooded roads recorded.')
      else ...[
        Text(
          '${figures.active} active · ${figures.reopened} reopened',
          key: const Key('flooded_road_totals'),
          style: theme.textTheme.titleLarge,
        ),
        _table(theme, 'District', figures.byDistrict),
        _table(theme, 'Road category', figures.byCategory),
        _table(theme, 'Water depth', figures.byDepth),
        _table(theme, 'Water trend', figures.byTrend),
        const SizedBox(height: 12),
        Text('Average time', style: theme.textTheme.titleSmall),
        for (final (label, time) in [
          ('Flooded to receded', figures.floodedToReceded),
          ('Receded to reopened', figures.recededToReopened),
          ('Flooded to reopened', figures.floodedToReopened),
        ])
          Text('$label: ${FloodedRoadStats.durationLabel(time)}'),
      ],
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: const Key('include_roads_in_briefing'),
          onPressed: () => onInclude(figures),
          icon: const Icon(Icons.post_add),
          label: const Text('Include in Shift Briefing'),
        ),
      ),
    ];
  }

  Widget _table(ThemeData theme, String title, List<FloodedRoadGroup> groups) {
    TableRow row(
      String label,
      String active,
      String reopened, {
      bool header = false,
    }) {
      final style = header ? theme.textTheme.titleSmall : null;
      return TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(label, style: style),
          ),
          Text(active, textAlign: TextAlign.end, style: style),
          Text(reopened, textAlign: TextAlign.end, style: style),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Table(
        columnWidths: const {1: FixedColumnWidth(72), 2: FixedColumnWidth(88)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          row(title, 'Active', 'Reopened', header: true),
          for (final group in groups)
            row(
              FloodedRoadStats.labelOf(group.label),
              '${group.active}',
              '${group.reopened}',
            ),
        ],
      ),
    );
  }
}
