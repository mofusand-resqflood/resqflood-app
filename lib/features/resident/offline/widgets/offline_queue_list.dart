import 'package:flutter/material.dart';

import '../../../../models/offline_item.dart';

class OfflineQueueList extends StatelessWidget {
  const OfflineQueueList({super.key, required this.items});

  final List<OfflineItem> items;

  String _typeLabel(String type) {
    switch (type) {
      case 'sos':
        return 'Emergency request';
      case 'update':
        return 'Quick update';
      case 'road_report':
      case 'blocked_road':
        return 'Road report';
      default:
        return 'Offline submission';
    }
  }

  String _itemDescription(OfflineItem item) {
    final payload = item.decodedPayload;

    for (final key in [
      'description',
      'note',
      'road_name',
      'status',
      'urgency',
    ]) {
      final value = payload[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return 'Saved on this device';
  }

  String _statusLabel(OfflineItemStatus status) {
    switch (status) {
      case OfflineItemStatus.pending:
        return 'Waiting';
      case OfflineItemStatus.syncing:
        return 'Sending';
      case OfflineItemStatus.failed:
        return 'Retry needed';
      case OfflineItemStatus.synced:
        return 'Sent';
    }
  }

  Color _statusColor(BuildContext context, OfflineItemStatus status) {
    switch (status) {
      case OfflineItemStatus.pending:
        return Colors.orange.shade800;
      case OfflineItemStatus.syncing:
        return Theme.of(context).colorScheme.primary;
      case OfflineItemStatus.failed:
        return Theme.of(context).colorScheme.error;
      case OfflineItemStatus.synced:
        return Colors.green.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(
                Icons.cloud_done_outlined,
                color: Colors.green.shade700,
                size: 28,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Nothing is waiting to send.',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (final item in items)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest,
                child: Icon(
                  item.requestType == 'sos'
                      ? Icons.sos_outlined
                      : item.requestType == 'road_report' ||
                            item.requestType == 'blocked_road'
                      ? Icons.map_outlined
                      : Icons.edit_note,
                ),
              ),
              title: Text(
                _typeLabel(item.requestType),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_itemDescription(item)),
                    const SizedBox(height: 4),
                    Text(
                      'Saved ${_formatDate(item.createdAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (item.lastError != null &&
                        item.lastError!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.lastError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              trailing: Text(
                _statusLabel(item.status),
                style: TextStyle(
                  color: _statusColor(context, item.status),
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              isThreeLine: true,
            ),
          ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '${local.day}/${local.month}/${local.year} '
        '$hour:$minute $period';
  }
}
