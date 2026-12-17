// ResQFlood | Shelter Manager | Home: Main dashboard
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/aid_pledge.dart';
import '../../../services/pledge_service.dart';
import 'widgets/active_delivery_card.dart';
import 'widgets/quick_launchpad.dart';
import 'widgets/top_need_card.dart';

import 'widgets/top_need_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.onOpenLiveTracking,
    this.onOpenNeedsTab,
    this.onOpenStockTab,
    this.pledgeService,
  });

  final VoidCallback? onOpenLiveTracking;
  final VoidCallback? onOpenNeedsTab;
  final VoidCallback? onOpenStockTab;
  final PledgeService? pledgeService;

  @override
  Widget build(BuildContext context) {
    final service = pledgeService ?? PledgeService.instance;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      key: const PageStorageKey<String>('shelter_home'),
      padding: const EdgeInsets.only(bottom: 88),
      children: [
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