import 'package:flutter/material.dart';

import '../../../../services/analytics_service.dart';

class AreaPerformanceTable extends StatelessWidget {
  const AreaPerformanceTable({super.key, required this.areas});

  final List<AreaPerformance> areas;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const ValueKey('area_performance_table'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.map_outlined, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Area Performance by Zone',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${areas.length} zones',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Cases received, current status and median acknowledgement time.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (areas.isEmpty)
              const _EmptyTableMessage(
                message: 'No area activity in this reporting period.',
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 22,
                  headingRowHeight: 44,
                  dataRowMinHeight: 48,
                  dataRowMaxHeight: 56,
                  columns: const [
                    DataColumn(label: Text('Zone')),
                    DataColumn(label: Text('Received'), numeric: true),
                    DataColumn(label: Text('Active'), numeric: true),
                    DataColumn(label: Text('Resolved'), numeric: true),
                    DataColumn(label: Text('Ack Median'), numeric: true),
                  ],
                  rows: areas.map((area) {
                    return DataRow(
                      cells: [
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: Text(
                              area.zone,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        DataCell(Text('${area.received}')),
                        DataCell(Text('${area.active}')),
                        DataCell(Text('${area.resolved}')),
                        DataCell(Text(_formatMinutes(area.medianAckMinutes))),
                      ],
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Ack Median is measured in minutes from case creation to first acknowledgement.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatMinutes(double? value) {
    if (value == null) return '—';
    return '${value.toStringAsFixed(1)} min';
  }
}

class _EmptyTableMessage extends StatelessWidget {
  const _EmptyTableMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          message,
          style: Theme.of(context).textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
