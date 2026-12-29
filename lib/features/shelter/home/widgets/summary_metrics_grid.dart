import 'package:flutter/material.dart';

import '../../../../core/last_updated_label.dart';
import '../../../../services/dashboard_metrics_service.dart';

enum ShelterMetricType { pledges, families, space, lowStock }

class SummaryMetricsGrid extends StatefulWidget {
  final DashboardMetricsService service;
  final String? shelterId;
  final void Function(ShelterMetricType type)? onMetricTap;

  const SummaryMetricsGrid({
    super.key,
    required this.service,
    this.shelterId,
    this.onMetricTap,
  });

  @override
  State<SummaryMetricsGrid> createState() => _SummaryMetricsGridState();
}

class _SummaryMetricsGridState extends State<SummaryMetricsGrid> {
  late Stream<DashboardMetrics> _stream;

  @override
  void initState() {
    super.initState();
    _stream = widget.service.watchMetrics(shelterId: widget.shelterId);
  }

  @override
  void didUpdateWidget(covariant SummaryMetricsGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service ||
        oldWidget.shelterId != widget.shelterId) {
      _stream = widget.service.watchMetrics(shelterId: widget.shelterId);
    }
  }

  void _handleTap(BuildContext context, ShelterMetricType type) {
    final onTap = widget.onMetricTap;
    if (onTap != null) {
      onTap(type);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Opening ${type.name}...')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DashboardMetrics>(
      stream: _stream,
      builder: (context, snapshot) {
        final metrics = snapshot.data ?? const DashboardMetrics();

        final grid = GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 4,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 132,
          ),
          itemBuilder: (context, index) {
            switch (index) {
              case 0:
                return _MetricCard(
                  key: const Key('metric_active_pledges'),
                  title: 'Active Pledges',
                  value: '${metrics.activePledges}',
                  subtitle: 'Offered & in transit',
                  icon: Icons.volunteer_activism,
                  color: Colors.blue.shade700,
                  onTap: () => _handleTap(context, ShelterMetricType.pledges),
                );
              case 1:
                return _MetricCard(
                  key: const Key('metric_families_aided'),
                  title: 'Families Aided',
                  value: '${metrics.familiesAided}',
                  subtitle: 'Registered households',
                  icon: Icons.family_restroom,
                  color: Colors.teal.shade700,
                  onTap: () => _handleTap(context, ShelterMetricType.families),
                );
              case 2:
                return _MetricCard(
                  key: const Key('metric_shelter_space'),
                  title: 'Shelter Space',
                  value: '${metrics.spacePercentage}%',
                  subtitle: '${metrics.bedsLeft} beds left',
                  icon: Icons.bed_outlined,
                  color: metrics.isLowSpace
                      ? Colors.red.shade700
                      : Colors.green.shade700,
                  onTap: () => _handleTap(context, ShelterMetricType.space),
                );
              default:
                return _MetricCard(
                  key: const Key('metric_low_stock'),
                  title: 'Low Stock Items',
                  value: '${metrics.lowStockItems}',
                  subtitle: metrics.lowStockItems > 0
                      ? 'Needs restock'
                      : 'Stock healthy',
                  icon: Icons.warning_amber_rounded,
                  color: metrics.lowStockItems > 0
                      ? Colors.orange.shade800
                      : Colors.green.shade700,
                  onTap: () => _handleTap(context, ShelterMetricType.lowStock),
                );
            }
          },
        );

        // RQF-450: Shelter Space is old while the phone is offline.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            grid,
            LastUpdatedLabel(updatedAt: metrics.shelterUpdatedAt),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _MetricCard({
    super.key,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: Colors.grey.shade400,
                    size: 18,
                  ),
                ],
              ),
              const Spacer(),
              Text(
                value,
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
