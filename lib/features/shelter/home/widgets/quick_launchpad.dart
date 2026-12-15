// ResQFlood | Shelter Manager | Home: Three quick actions
import 'package:flutter/material.dart';

import '../../../../models/aid_pledge.dart';
import '../../../../services/pledge_service.dart';
import '../../pledge/new_aid_pledge_sheet.dart';

class QuickLaunchpad extends StatelessWidget {
  const QuickLaunchpad({
    super.key,
    this.onOpenNeeds,
    this.onOpenStock,
    this.pledgeService,
  });

  final VoidCallback? onOpenNeeds;
  final VoidCallback? onOpenStock;
  final PledgeService? pledgeService;

  Future<void> _openQuickPledge(BuildContext context) async {
    await NewAidPledgeSheet.show(
      context,
      prefill: AidPledgePrefill.fromHomeQuickAction(),
      pledgeService: pledgeService,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Actions',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickActionTile(
                  key: const Key('home_quick_pledge_button'),
                  icon: Icons.volunteer_activism,
                  label: 'New Pledge',
                  containerColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  onTap: () => _openQuickPledge(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickActionTile(
                  key: const Key('home_quick_needs_button'),
                  icon: Icons.campaign_outlined,
                  label: 'Area Needs',
                  containerColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                  onTap: onOpenNeeds,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickActionTile(
                  key: const Key('home_quick_stock_button'),
                  icon: Icons.inventory_2_outlined,
                  label: 'Stock',
                  containerColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                  onTap: onOpenStock,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.containerColor,
    required this.foregroundColor,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color containerColor;
  final Color foregroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: containerColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: foregroundColor),
              const SizedBox(height: 6),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: foregroundColor,
                      fontWeight: FontWeight.w600,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}