import 'package:flutter/material.dart';

import '../../../../core/tr.dart';

class RequestProgressStepper extends StatelessWidget {
  const RequestProgressStepper({
    super.key,
    required this.status,
    this.milestoneTimes = const {},
  });

  final String status;
  final Map<String, DateTime> milestoneTimes;

  static const _milestones = [
    _Milestone(
      title: 'Request Acknowledged',
      description: 'Your emergency request has been acknowledged.',
      key: 'acknowledged',
      icon: Icons.mark_email_read_outlined,
    ),
    _Milestone(
      title: 'Team Assigned',
      description: 'A response team has been assigned.',
      key: 'assigned',
      icon: Icons.groups_outlined,
    ),
    _Milestone(
      title: 'On the Way',
      description: 'The response team is travelling to your location.',
      key: 'on_the_way',
      icon: Icons.directions_car_outlined,
    ),
    _Milestone(
      title: 'Rescue Completed',
      description: 'The rescue operation has been completed.',
      key: 'rescued',
      icon: Icons.check_circle_outline,
    ),
  ];

  int get _currentStep {
    switch (status.toLowerCase().trim()) {
      case 'acknowledged':
        return 0;
      case 'assigned':
        return 1;
      case 'on_the_way':
      case 'on_scene':
      case 'transporting':
        return 2;
      case 'rescued':
        return 3;
      default:
        return -1;
    }
  }

  String _formatTimestamp(BuildContext context, DateTime? timestamp) {
    if (timestamp == null) return 'Time not recorded';

    final local = timestamp.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(local);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(local));

    return '$date · $time';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentStep = _currentStep;
    final primary = theme.colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TrText(
              'Request Progress',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            for (var index = 0; index < _milestones.length; index++)
              _buildMilestone(
                context,
                milestone: _milestones[index],
                index: index,
                currentStep: currentStep,
                primary: primary,
                isLast: index == _milestones.length - 1,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMilestone(
    BuildContext context, {
    required _Milestone milestone,
    required int index,
    required int currentStep,
    required Color primary,
    required bool isLast,
  }) {
    final theme = Theme.of(context);
    final isComplete = index <= currentStep;
    final isCurrent = index == currentStep;
    final timestamp = milestoneTimes[milestone.key];

    final color = isComplete ? primary : theme.colorScheme.outline;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isComplete
                        ? primary
                        : theme.colorScheme.surfaceContainerHighest,
                    border: Border.all(color: color, width: 1.5),
                  ),
                  child: Icon(
                    isComplete ? Icons.check : milestone.icon,
                    size: 17,
                    color: isComplete
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: index < currentStep
                          ? primary
                          : theme.colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: isLast ? 0 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TrText(
                    milestone.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isComplete
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(milestone.description, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 5),
                  Text(
                    isComplete
                        ? _formatTimestamp(context, timestamp)
                        : 'Waiting for update',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isCurrent
                          ? primary
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: isCurrent
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Milestone {
  const _Milestone({
    required this.title,
    required this.description,
    required this.key,
    required this.icon,
  });

  final String title;
  final String description;
  final String key;
  final IconData icon;
}
