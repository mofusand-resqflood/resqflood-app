// ResQFlood | Shelter Manager | Check-in: Check in and check out (RQF-431)
import 'package:flutter/material.dart';

import '../../../../core/last_updated_label.dart';
import '../../../../models/household.dart';
import '../../../../models/shelter.dart';

/// Shows the live occupancy, and the Check In, Check Out and Flag Need buttons.
class CheckinActionsBar extends StatelessWidget {
  const CheckinActionsBar({
    super.key,
    required this.shelter,
    required this.household,
    required this.onCheckIn,
    required this.onCheckOut,
    required this.onFlagNeed,
    this.busy = false,
    this.lastKnown,
  });

  /// The manager's shelter, or null while the live count is not available.
  final Shelter? shelter;

  /// RQF-450: shown with its time while [shelter] is null. It can be old, so
  /// it never blocks a check-in.
  final ({Shelter shelter, DateTime updatedAt})? lastKnown;

  /// The scanned household, or null when nothing is scanned yet.
  final Household? household;

  final VoidCallback onCheckIn;
  final VoidCallback onCheckOut;
  final VoidCallback onFlagNeed;
  final bool busy;

  /// Why check-in is not possible, or null. The database checks this again.
  String? get _blockedReason {
    final shelter = this.shelter;
    final household = this.household;
    if (shelter == null || household == null || household.alreadyCheckedIn) {
      return null;
    }
    if (shelter.status == 'closed') return 'This shelter is closed.';
    if (shelter.status == 'full') return 'This shelter is full.';
    if (shelter.capacity > 0 && household.peopleCount > shelter.freePlaces) {
      return 'Only ${shelter.freePlaces} places are left for '
          '${household.peopleCount} people.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final household = this.household;
    final blockedReason = _blockedReason;
    final canCheckIn =
        !busy &&
        household != null &&
        !household.alreadyCheckedIn &&
        blockedReason == null;
    final canCheckOut =
        !busy && household != null && household.alreadyCheckedIn;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _OccupancyLine(shelter: shelter, lastKnown: lastKnown),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('check_in_button'),
                    onPressed: canCheckIn ? onCheckIn : null,
                    icon: const Icon(Icons.login),
                    label: const Text('Check In'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('check_out_button'),
                    onPressed: canCheckOut ? onCheckOut : null,
                    icon: const Icon(Icons.logout),
                    label: const Text('Check Out'),
                  ),
                ),
              ],
            ),
            if (household == null || blockedReason != null) ...[
              const SizedBox(height: 8),
              Text(
                blockedReason ?? 'Scan a household to check in or check out.',
                key: const Key('checkin_actions_hint'),
                style: TextStyle(
                  color: blockedReason == null
                      ? colors.onSurfaceVariant
                      : colors.error,
                ),
              ),
            ],
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('flag_need_button'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: busy ? null : onFlagNeed,
              icon: const Icon(Icons.campaign),
              label: const Text('Flag Need'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OccupancyLine extends StatelessWidget {
  const _OccupancyLine({required this.shelter, this.lastKnown});

  final Shelter? shelter;
  final ({Shelter shelter, DateTime updatedAt})? lastKnown;

  static String _text(Shelter shelter) => shelter.capacity > 0
      ? '${shelter.currentOccupancy} / ${shelter.capacity}'
      : '${shelter.currentOccupancy}';

  @override
  Widget build(BuildContext context) {
    final shelter = this.shelter;
    if (shelter == null) {
      final lastKnown = this.lastKnown;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Live occupancy is not available right now.'),
          if (lastKnown != null) ...[
            const SizedBox(height: 4),
            Text(
              'Last known occupancy: ${_text(lastKnown.shelter)}',
              key: const Key('last_known_occupancy'),
            ),
            LastUpdatedLabel(
              updatedAt: lastKnown.updatedAt,
              alwaysShow: true,
              staleAfter: const Duration(minutes: 5),
            ),
          ],
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: Text(
            'Occupancy: ${_text(shelter)}',
            key: const Key('live_occupancy'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Text(
          shelter.statusLabel,
          key: const Key('live_shelter_status'),
          style: TextStyle(
            color: shelter.statusColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
