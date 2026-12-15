// ResQFlood | First Responder | Teams: Team status card (RQF-379)
import 'package:flutter/material.dart';
import '../../../../models/team.dart';

class TeamCard extends StatelessWidget {
  const TeamCard({
    super.key,
    required this.team,
  });

  final Team team;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final badgeStyle = _statusBadgeStyle(team.normalizedStatus, colors);
    final loadRatio = team.maxLoad > 0
        ? (team.currentLoad / team.maxLoad).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      key: ValueKey('team_card_${team.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: badgeStyle.backgroundColor,
                  child: Icon(
                    badgeStyle.icon,
                    color: badgeStyle.foregroundColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        team.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 15,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              team.zoneName,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeStyle.backgroundColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    team.statusLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: badgeStyle.foregroundColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Current Load',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${team.currentLoad} / ${team.maxLoad} active ${team.currentLoad == 1 ? 'case' : 'cases'}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: loadRatio,
                minHeight: 6,
                backgroundColor: colors.surfaceContainerHighest,
                color: badgeStyle.foregroundColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _StatusBadgeStyle _statusBadgeStyle(
    String normalizedStatus,
    ColorScheme colors,
  ) {
    switch (normalizedStatus) {
      case 'available':
        return _StatusBadgeStyle(
          backgroundColor: const Color(0xFFE6F4EA),
          foregroundColor: const Color(0xFF137333),
          icon: Icons.check_circle_outline,
        );
      case 'en_route':
        return _StatusBadgeStyle(
          backgroundColor: const Color(0xFFFEF7E0),
          foregroundColor: const Color(0xFFB06000),
          icon: Icons.directions_boat_outlined,
        );
      case 'on_scene':
        return _StatusBadgeStyle(
          backgroundColor: const Color(0xFFE8F0FE),
          foregroundColor: const Color(0xFF1967D2),
          icon: Icons.emergency_outlined,
        );
      default:
        return _StatusBadgeStyle(
          backgroundColor: colors.secondaryContainer,
          foregroundColor: colors.onSecondaryContainer,
          icon: Icons.groups_outlined,
        );
    }
  }
}

class _StatusBadgeStyle {
  const _StatusBadgeStyle({
    required this.backgroundColor,
    required this.foregroundColor,
    required this.icon,
  });

  final Color backgroundColor;
  final Color foregroundColor;
  final IconData icon;
}
