// ResQFlood | First Responder | Reports: Unassigned, pending, offline-origin
import 'package:flutter/material.dart';
import '../../../../models/rescue_case.dart';

class OperationalQualityCard extends StatelessWidget {
  const OperationalQualityCard({
    super.key,
    this.cases = const [],
  });

  final List<RescueCase> cases;

  @override
  Widget build(BuildContext context) {
    final unassignedCount = cases
        .where((c) => c.assignedTeamId == null && c.status != 'resolved')
        .length;
    final pendingCount = cases.where((c) => c.status == 'pending').length;
    final smsCount = cases.where((c) => c.isSmsOrigin).length;
    final offlineSyncCount =
        cases.where((c) => c.isOfflineSync && !c.isSmsOrigin).length;
    final offlineOriginTotal = smsCount + offlineSyncCount;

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
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Unassigned',
                    value: '$unassignedCount',
                    color: Colors.orange,
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: 'Pending',
                    value: '$pendingCount',
                    color: Colors.blue,
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: 'Offline-Origin',
                    value: '$offlineOriginTotal',
                    subtitle: '$smsCount SMS · $offlineSyncCount sync',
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
