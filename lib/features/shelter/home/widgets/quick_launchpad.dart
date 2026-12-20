// ResQFlood | Shelter Manager | Home: Quick launchpad
import 'package:flutter/material.dart';

import '../../../../models/aid_pledge.dart';
import '../../../../services/pledge_service.dart';
import '../../checkin/shelter_checkin_sheet.dart';
import '../../occupancy/occupancy_sheet.dart';
import '../../pledge/new_aid_pledge_sheet.dart';
import '../../profile/org_profile_sheet.dart';

class QuickLaunchpad extends StatelessWidget {
  const QuickLaunchpad({
    super.key,
    this.onOpenNeeds,
    this.onOpenStock,
    this.onOpenCheckin,
    this.pledgeService,
  });

  final VoidCallback? onOpenNeeds;
  final VoidCallback? onOpenStock;

  /// The app shell already keeps one check-in screen (with its camera) in the
  /// Check-in tab. When it gives this callback, the button switches to that
  /// tab. Opening a second one would start a second camera and fail.
  /// Without the callback, the button opens the check-in sheet.
  final VoidCallback? onOpenCheckin;
  final PledgeService? pledgeService;

  Future<void> _openQuickPledge(BuildContext context) async {
    await NewAidPledgeSheet.show(
      context,
      prefill: AidPledgePrefill.fromHomeQuickAction(),
      pledgeService: pledgeService,
    );
  }

  /// Opens one of the three launchpad sheets (RQF-413).
  Future<void> _openSheet(
    BuildContext context,
    Widget sheet, {
    double heightFactor = 0.9,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.of(sheetContext).size.height * heightFactor,
        child: sheet,
      ),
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
          Text('Quick Launchpad', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickActionTile(
                  key: const Key('home_quick_checkin_button'),
                  icon: Icons.qr_code_scanner,
                  label: 'Shelter Check-in',
                  containerColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                  onTap: () {
                    final openTab = onOpenCheckin;
                    if (openTab != null) {
                      openTab();
                      return;
                    }
                    _openSheet(
                      context,
                      const ShelterCheckinSheet(),
                      heightFactor: 0.95,
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickActionTile(
                  key: const Key('home_quick_occupancy_button'),
                  icon: Icons.people_alt_outlined,
                  label: 'Occupancy',
                  containerColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                  onTap: () => _openSheet(context, const OccupancySheet()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickActionTile(
                  key: const Key('home_quick_org_profile_button'),
                  icon: Icons.business_outlined,
                  label: 'Org Profile',
                  containerColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  onTap: () => _openSheet(context, const OrgProfileSheet()),
                ),
              ),
            ],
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
