import 'package:flutter/material.dart';

import '../../../../models/rescue_case.dart';
import '../case_details_screen.dart';

class CaseSummaryCard extends StatelessWidget {
  const CaseSummaryCard({
    super.key,
    required this.rescueCase,
    this.onDetails,
  });

  final RescueCase rescueCase;

  /// Tests pass a callback. In the app this stays null and the Details
  /// button opens the Case Details screen.
  final VoidCallback? onDetails;

  Color get _priorityColor {
    switch (rescueCase.priority.toUpperCase()) {
      case 'P1':
        return Colors.red;
      case 'P2':
        return Colors.orange;
      case 'P3':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  String get _priorityLabel {
    switch (rescueCase.priority.toUpperCase()) {
      case 'P1':
        return 'CRITICAL';
      case 'P2':
        return 'HIGH';
      case 'P3':
        return 'MEDIUM';
      default:
        return 'LOW';
    }
  }

  String get _statusLabel {
    switch (rescueCase.status.toLowerCase()) {
      case 'pending':
        return 'Pending';
      case 'acknowledged':
        return 'Acknowledged';
      case 'assigned':
        return 'Assigned';
      case 'on_the_way':
      case 'in_progress':
        return 'En route';
      case 'on_scene':
        return 'On scene';
      case 'transporting':
        return 'Transporting';
      case 'resolved':
      case 'rescued':
        return 'Resolved';
      default:
        return rescueCase.status.replaceAll('_', ' ');
    }
  }

  String get _locationLabel {
    if (rescueCase.latitude != null && rescueCase.longitude != null) {
      return '${rescueCase.latitude!.toStringAsFixed(5)}, '
          '${rescueCase.longitude!.toStringAsFixed(5)}';
    }
    return 'Location not available';
  }

  List<String> get _reasonLabels {
    final tags = rescueCase.vulnerableTags
        .where((tag) => tag.trim().isNotEmpty)
        .toList();

    if (tags.isEmpty) {
      final description = rescueCase.description.trim();
      return [description.isNotEmpty ? description : 'Not provided'];
    }

    return tags;
  }

  void _openDetails(BuildContext context) {
    final callback = onDetails;
    if (callback != null) {
      callback();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CaseDetailsScreen(caseId: rescueCase.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final priorityColor = _priorityColor;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: priorityColor.withValues(alpha: 0.35),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _priorityLabel,
                    style: TextStyle(
                      color: priorityColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
                Text(
                  rescueCase.caseRef,
                  style: const TextStyle(
                    color: Colors.grey,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              rescueCase.title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            const Text(
              'REASON',
              style: TextStyle(
                fontSize: 10,
                color: Colors.grey,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _reasonLabels.map((reason) {
                return Chip(
                  label: Text(
                    reason,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  labelStyle: const TextStyle(fontSize: 11),
                  backgroundColor: Colors.blueGrey.withValues(alpha: 0.08),
                  side: BorderSide.none,
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.location_on_outlined,
              label: 'Location',
              value: _locationLabel,
            ),
            const SizedBox(height: 9),
            _InfoRow(
              icon: Icons.people_outline,
              label: 'Headcount',
              value: '${rescueCase.headcount} ${rescueCase.headcount == 1 ? 'person' : 'people'}',
            ),
            const SizedBox(height: 9),
            const _InfoRow(
              icon: Icons.map_outlined,
              label: 'Zone',
              value: 'Not provided',
            ),
            const SizedBox(height: 9),
            _InfoRow(
              icon: Icons.flag_outlined,
              label: 'Status',
              value: _statusLabel,
            ),
            if (rescueCase.isSmsOrigin ||
                rescueCase.isOfflineSync ||
                rescueCase.isDuplicate) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (rescueCase.isSmsOrigin)
                    const _SourceTag(
                      label: 'SMS',
                      icon: Icons.sms_outlined,
                      color: Colors.teal,
                    ),
                  if (rescueCase.isOfflineSync)
                    const _SourceTag(
                      label: 'Offline sync',
                      icon: Icons.cloud_off,
                      color: Colors.orange,
                    ),
                  if (rescueCase.isDuplicate)
                    const _SourceTag(
                      label: 'Duplicate',
                      icon: Icons.copy,
                      color: Colors.purple,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _openDetails(context),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Details'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        SizedBox(
          width: 76,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _SourceTag extends StatelessWidget {
  const _SourceTag({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
 