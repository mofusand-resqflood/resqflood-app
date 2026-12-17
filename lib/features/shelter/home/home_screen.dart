// ResQFlood | Shelter Manager | Home: Main dashboard
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/aid_pledge.dart';
import '../../../services/dashboard_metrics_service.dart';
import '../../../services/pledge_service.dart';
import 'widgets/active_delivery_card.dart';
import 'widgets/alert_banner.dart';
import 'widgets/quick_launchpad.dart';
import 'widgets/summary_metrics_grid.dart';
import 'widgets/top_need_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.onOpenLiveTracking,
    this.onOpenNeedsTab,
    this.onOpenStockTab,
    this.onOpenHouseholds,
    this.onOpenOccupancy,
    this.pledgeService,
    this.dashboardMetricsService,
    this.shelterId,
  });

  final VoidCallback? onOpenLiveTracking;
  final VoidCallback? onOpenNeedsTab;
  final VoidCallback? onOpenStockTab;
  final VoidCallback? onOpenHouseholds;
  final VoidCallback? onOpenOccupancy;
  final PledgeService? pledgeService;
  final DashboardMetricsService? dashboardMetricsService;
  final String? shelterId;

  @override
  Widget build(BuildContext context) {
    final service = pledgeService ?? PledgeService.instance;
    final metricsService =
        dashboardMetricsService ?? DashboardMetricsService();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      key: const PageStorageKey<String>('shelter_home'),
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        // RQF-410: Latest command alert banner
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: AlertBanner(
            onTap: onOpenNeedsTab,
          ),
        ),

        // RQF-410: Realtime summary metrics grid
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: SummaryMetricsGrid(
            service: metricsService,
            shelterId: shelterId,
            onMetricTap: (type) => _onMetricTap(context, type),
          ),
        ),

        const SizedBox(height: 8),

        ActiveDeliveryCard(
          onOpenLiveTracking: onOpenLiveTracking,
        ),
        QuickLaunchpad(
          onOpenNeeds: onOpenNeedsTab,
          onOpenStock: onOpenStockTab,
          pledgeService: service,
        ),
        TopNeedCard(
          pledgeService: service,
        ),
        ValueListenableBuilder<List<AidPledge>>(
          valueListenable: service.pledgesNotifier,
          builder: (context, pledges, _) {
            if (pledges.isEmpty) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Registered Aid Pledges (${pledges.length})',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ...pledges.map((pledge) {
                    final qtyText =
                    pledge.quantity == pledge.quantity.roundToDouble()
                        ? pledge.quantity.toInt().toString()
                        : pledge.quantity.toString();
                    return Card(
                      key: Key(
                        'offered_pledge_card_${pledge.id ?? pledge.aidType}',
                      ),
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: colors.primaryContainer,
                          child: Icon(
                            Icons.volunteer_activism,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        title: Text(
                          '${pledge.aidType} ($qtyText ${pledge.unit})',
                        ),
                        subtitle: Text(
                          '${pledge.destinationPps} · '
                              '${DateFormat('d MMM, h:mm a').format(pledge.deliveryTime)}',
                        ),
                        trailing: Chip(
                          label: Text(pledge.status),
                          backgroundColor: colors.secondaryContainer,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  void _onMetricTap(BuildContext context, ShelterMetricType type) {
    switch (type) {
      case ShelterMetricType.lowStock:
        if (onOpenStockTab != null) {
          onOpenStockTab!();
        } else {
          _showFallback(context, 'Opening Low Stock Items...');
        }
        break;
      case ShelterMetricType.pledges:
        if (onOpenNeedsTab != null) {
          onOpenNeedsTab!();
        } else if (onOpenLiveTracking != null) {
          onOpenLiveTracking!();
        } else {
          _showFallback(context, 'Opening Active Pledges...');
        }
        break;
      case ShelterMetricType.families:
        if (onOpenHouseholds != null) {
          onOpenHouseholds!();
        } else {
          _showFallback(context, 'Opening Families Aided / households...');
        }
        break;
      case ShelterMetricType.space:
        if (onOpenOccupancy != null) {
          onOpenOccupancy!();
        } else {
          _showFallback(context, 'Opening Shelter Space details...');
        }
        break;
    }
  }

  void _showFallback(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.blueGrey.shade800,
      ),
    );
  }
}