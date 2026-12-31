import 'package:flutter/material.dart';

import '../../../../models/rescue_case.dart';

class OperationalQualityCard extends StatelessWidget {
  const OperationalQualityCard({
    super.key,
    this.cases = const [],
    this.unassignedCount,
    this.pendingCount,
    this.offlineOriginCount,
    this.smsCount,
    this.offlineSyncCount,
  });

  final List<RescueCase> cases;
  final int? unassignedCount;
  final int? pendingCount;
  final int? offlineOriginCount;
  final int? smsCount;
  final int? offlineSyncCount;

  @override
  Widget build(BuildContext context) {
    final unassigned =
        unassignedCount ??
        cases
            .where(
              (c) =>
                  c.assignedTeamId == null &&
                  (c.status == 'pending' || c.status == 'acknowledged'),
            )
            .length;
    final pending =
        pendingCount ?? cases.where((c) => c.status == 'pending').length;
    final sms = smsCount ?? cases.where((c) => c.isSmsOrigin).length;
    final offlineSync =
        offlineSyncCount ??
        cases.where((c) => c.isOfflineSync && !c.isSmsOrigin).length;
    final offlineTotal = offlineOriginCount ?? sms + offlineSync;

    return Card(
      key: const ValueKey('operational_quality_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Operational Queue & Offline-Origin Reports',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Unassigned',
                    value: '$unassigned',
                    color: Colors.orange,
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: 'Pending',
                    value: '$pending',
                    color: Colors.blue,
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: 'Offline-Origin',
                    value: '$offlineTotal',
                    subtitle: '$sms SMS \u00B7 $offlineSync sync',
                    color: Colors.teal,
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

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
    this.subtitle,
  });

  final String label;
  final String value;
  final Color color;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
      ],
    );
  }
}
