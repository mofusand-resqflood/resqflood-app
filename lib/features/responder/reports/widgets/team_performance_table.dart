import 'package:flutter/material.dart';

import '../../../../services/analytics_service.dart';

class TeamPerformanceTable extends StatelessWidget {
  const TeamPerformanceTable({super.key, required this.teams});

  final List<TeamPerformance> teams;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const ValueKey('team_performance_table'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.groups_outlined, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Team Performance',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${teams.length} teams',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Resolved cases, median arrival time and currently assigned workload.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (teams.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No teams found for this station.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 24,
                  headingRowHeight: 44,
                  dataRowMinHeight: 48,
                  dataRowMaxHeight: 56,
                  columns: const [
                    DataColumn(label: Text('Team')),
                    DataColumn(label: Text('Resolved Cases'), numeric: true),
                    DataColumn(label: Text('Median Arrival'), numeric: true),
                    DataColumn(label: Text('Current Load'), numeric: true),
                  ],
                  rows: teams.map((team) {
                    return DataRow(
                      cells: [
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: Text(
                              team.teamName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        DataCell(Text('${team.resolvedCases}')),
                        DataCell(
                          Text(_formatMinutes(team.medianArrivalMinutes)),
                        ),
                        DataCell(
                          Text(
                            '${team.currentLoad}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: team.currentLoad > 0
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Median Arrival is measured in minutes from case creation to first on-scene update. Current Load includes active assigned cases.',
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
    if (value == null) return 'N/A';
    return '${value.toStringAsFixed(1)} min';
  }
}
