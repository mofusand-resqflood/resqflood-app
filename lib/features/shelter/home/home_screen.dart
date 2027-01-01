// ResQFlood | Shelter Manager | Home: Main dashboard
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/app_routes.dart';
import '../../../models/aid_pledge.dart';
import '../../../services/dashboard_metrics_service.dart';
import '../../../services/dispatch_match_service.dart';
import '../../../services/pledge_service.dart';
import 'widgets/active_delivery_card.dart';
import 'widgets/alert_banner.dart';
import 'widgets/quick_launchpad.dart';
import 'widgets/responder_arrivals_card.dart';
import 'widgets/summary_metrics_grid.dart';
import 'widgets/top_need_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    this.topNeedSectors,
    super.key,
    this.onOpenLiveTracking,
    this.onOpenNeedsTab,
    this.onOpenStockTab,
    this.onOpenHouseholds,
    this.onOpenOccupancy,
    this.onOpenPledges,
    this.pledgeService,
    this.dashboardMetricsService,
    this.shelterId,
  });

  final VoidCallback? onOpenLiveTracking;
  final VoidCallback? onOpenNeedsTab;
  final VoidCallback? onOpenStockTab;
  final VoidCallback? onOpenHouseholds;
  final VoidCallback? onOpenOccupancy;

  /// RQF-429: optional. Without it, Active Pledges opens My Pledges.
  final VoidCallback? onOpenPledges;
  final PledgeService? pledgeService;
  final DashboardMetricsService? dashboardMetricsService;

  /// Fixed needs for the Top Need card. When null the real needs are read.
  final List<SectorNeed>? topNeedSectors;

  /// Optional. Without it the grid uses the signed-in manager's shelter.
  final String? shelterId;

  /// Opens the tab or screen that matches the tapped number.
  void _onMetricTap(BuildContext context, ShelterMetricType type) {
    final VoidCallback? open = switch (type) {
      ShelterMetricType.pledges => onOpenPledges ??
          () => Navigator.of(context).pushNamed(AppRoutes.shelterPledges),
      ShelterMetricType.families => onOpenHouseholds,
      ShelterMetricType.space => onOpenOccupancy,
      ShelterMetricType.lowStock => onOpenStockTab,
    };
    if (open != null) {
      open();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Opening ${type.name}...')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = pledgeService ?? PledgeService.instance;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      key: const PageStorageKey<String>('shelter_home'),
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        // RQF-410: latest command alert
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: AlertBanner(onTap: onOpenNeedsTab),
        ),
        // RQF-447: families dropped off by responders
        ResponderArrivalsCard(onTap: onOpenHouseholds),
        // RQF-410: live summary numbers
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SummaryMetricsGrid(
            service: dashboardMetricsService ?? DashboardMetricsService(),
            shelterId: shelterId,
            onMetricTap: (type) => _onMetricTap(context, type),
          ),
        ),
        ActiveDeliveryCard(
          onOpenLiveTracking: onOpenLiveTracking,
        ),
        QuickLaunchpad(
          onOpenNeeds: onOpenNeedsTab,
          onOpenStock: onOpenStockTab,
          onOpenCheckin: onOpenHouseholds,
          pledgeService: service,
        ),
        TopNeedCard(
          sectors: topNeedSectors,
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
                      key: Key('offered_pledge_card_${pledge.id ?? pledge.aidType}'),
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
}