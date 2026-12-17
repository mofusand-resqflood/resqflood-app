// ResQFlood | Shelter Manager | Deliver: PPS, radio, drivers, vehicles, cargo
import 'package:flutter/material.dart';

import '../../../../models/convoy.dart';
import '../../../../services/convoy_service.dart';

/// RQF-421: Shows destination PPS address, radio channel, convoy drivers and
/// vehicles, and cargo details for a delivery.
class DropoffTeamCard extends StatelessWidget {
  const DropoffTeamCard({
    super.key,
    this.convoy,
    this.convoyStream,
  });

  /// Explicit convoy to display (used by tests or parent screens).
  final Convoy? convoy;

  /// Optional live stream source. Defaults to
  /// [ConvoyService.watchActiveConvoy] when neither [convoy] nor
  /// [convoyStream] is provided.
  final Stream<Convoy?>? convoyStream;

  Stream<Convoy?> _resolveStream() {
    if (convoyStream != null) return convoyStream!;
    try {
      return ConvoyService().watchActiveConvoy();
    } catch (_) {
      // No database (for example offline start-up): show nothing rather
      // than an invented convoy.
      return Stream<Convoy?>.value(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (convoy != null) {
      return _DropoffTeamCardContent(convoy: convoy!);
    }

    return StreamBuilder<Convoy?>(
      stream: _resolveStream(),
      builder: (context, snapshot) {
        final active = snapshot.data;
        if (active == null) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Card(
              key: Key('dropoff_team_card_loading'),
              margin: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          }
          return const SizedBox.shrink();
        }
        return _DropoffTeamCardContent(convoy: active);
      },
    );
  }
}

class _DropoffTeamCardContent extends StatelessWidget {
  const _DropoffTeamCardContent({required this.convoy});

  final Convoy convoy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const Key('dropoff_team_card'),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_shipping_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Drop-off & Team Info',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  key: const Key('dropoff_convoy_code'),
                  label: Text('${convoy.code} · ${convoy.statusLabel}'),
                  backgroundColor: colors.primaryContainer,
                  labelStyle: TextStyle(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const Divider(height: 20),

            // 1. Destination PPS & address
            _InfoRow(
              key: const Key('dropoff_pps_row'),
              icon: Icons.location_on_outlined,
              label: 'Destination PPS',
              value: convoy.destinationPps.isNotEmpty
                  ? convoy.destinationPps
                  : 'Not set',
              subtitle: convoy.destinationAddress,
            ),
            const SizedBox(height: 12),

            // 2. Radio channel
            _InfoRow(
              key: const Key('dropoff_radio_row'),
              icon: Icons.radio_outlined,
              label: 'Radio Channel',
              value: convoy.radioChannel.isNotEmpty
                  ? convoy.radioChannel
                  : 'Not set',
            ),
            const SizedBox(height: 12),

            // 3. Convoy drivers & vehicles
            _InfoRow(
              key: const Key('dropoff_team_row'),
              icon: Icons.groups_outlined,
              label: 'Convoy Drivers & Vehicles',
              value: convoy.driverNames.isNotEmpty
                  ? convoy.driverNames.join(', ')
                  : 'Drivers not assigned yet',
              subtitle: convoy.displayVehicles.join(' · '),
            ),
            const SizedBox(height: 12),

            // 4. Cargo details
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cargo Details',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (convoy.cargoItems.isEmpty)
                        Text(
                          'Standard shelter relief load',
                          style: theme.textTheme.bodyMedium,
                        )
                      else
                        Wrap(
                          key: const Key('dropoff_cargo_wrap'),
                          spacing: 6,
                          runSpacing: 6,
                          children: convoy.cargoItems
                              .map(
                                (item) => Chip(
                                  label: Text(item),
                                  visualDensity: VisualDensity.compact,
                                ),
                              )
                              .toList(),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: colors.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 1),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}