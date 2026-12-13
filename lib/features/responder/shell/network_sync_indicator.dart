import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../services/connectivity_service.dart';
import '../../../services/sync_service.dart';

/// RQF-359: Displays the current network connection and last successful sync.
///
/// Connectivity is based on the available network interface. A successful
/// Last Sync timestamp is recorded by SyncService after a clean sync pass.
class NetworkSyncIndicator extends StatefulWidget {
  const NetworkSyncIndicator({
    super.key,
    this.connectivityService,
    this.lastSyncAt,
  });

  /// Optional dependency injection for widget tests.
  final ConnectivityService? connectivityService;

  /// Optional timestamp notifier for widget tests.
  final ValueListenable<DateTime?>? lastSyncAt;

  @override
  State<NetworkSyncIndicator> createState() => _NetworkSyncIndicatorState();
}

class _NetworkSyncIndicatorState extends State<NetworkSyncIndicator> {
  late final Stream<bool> _connectionStream;

  ConnectivityService get _connectivity =>
      widget.connectivityService ?? ConnectivityService();

  ValueListenable<DateTime?> get _lastSync =>
      widget.lastSyncAt ?? SyncService.instance.lastSyncAt;

  @override
  void initState() {
    super.initState();
    _connectionStream = _connectivity.connectionStream;
  }

  String _formatLastSync(DateTime? timestamp) {
    if (timestamp == null) return 'Last sync: Never';

    final local = timestamp.toLocal();

    final date =
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';

    final time =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';

    return 'Last sync: $date $time';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SizedBox(
      width: 155,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StreamBuilder<bool>(
            stream: _connectionStream,
            builder: (context, snapshot) {
              final connected = snapshot.data;
              final isOnline = connected == true;

              final label = connected == null
                  ? 'Checking connection'
                  : isOnline
                  ? 'Online'
                  : 'Offline';

              final statusColor = connected == null
                  ? colors.onSurfaceVariant
                  : isOnline
                  ? Colors.green.shade700
                  : colors.error;

              return Row(
                children: [
                  Icon(
                    connected == null
                        ? Icons.sync
                        : isOnline
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                    size: 16,
                    color: statusColor,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 3),
          ValueListenableBuilder<DateTime?>(
            valueListenable: _lastSync,
            builder: (context, timestamp, _) {
              return Text(
                _formatLastSync(timestamp),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              );
            },
          ),
        ],
      ),
    );
  }
}
