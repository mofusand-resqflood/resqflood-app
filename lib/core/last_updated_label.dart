// ResQFlood | All roles | How fresh is this information? (RQF-450)
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/connectivity_service.dart';

/// "just now", "5 min ago", "2 h ago" or "3 days ago".
String relativeTime(DateTime time, {DateTime? now}) {
  final age = (now ?? DateTime.now()).difference(time);
  if (age.inMinutes < 1) return 'just now';
  if (age.inHours < 1) return '${age.inMinutes} min ago';
  if (age.inDays < 1) return '${age.inHours} h ago';
  return age.inDays == 1 ? '1 day ago' : '${age.inDays} days ago';
}

/// Shows "Last updated 5 min ago" when the phone is offline or the
/// information is older than [staleAfter]. The text counts on by itself.
class LastUpdatedLabel extends StatefulWidget {
  const LastUpdatedLabel({
    super.key,
    required this.updatedAt,
    this.isOffline = false,
    this.staleAfter,
    this.alwaysShow = false,
    this.connection,
    this.clock,
  });

  /// When this phone last got the information. Null when it is not known.
  final DateTime? updatedAt;

  /// True when the caller already knows that it shows a saved copy.
  final bool isOffline;

  /// Leave it null for live information, which is only old when offline.
  final Duration? staleAfter;

  /// Also show the time when the information is fresh.
  final bool alwaysShow;

  /// Tests pass their own. The app uses the connection of the phone.
  final Stream<bool>? connection;
  final DateTime Function()? clock;

  @override
  State<LastUpdatedLabel> createState() => _LastUpdatedLabelState();
}

class _LastUpdatedLabelState extends State<LastUpdatedLabel> {
  StreamSubscription<bool>? _connection;
  Timer? _timer;
  bool _noNetwork = false;

  @override
  void initState() {
    super.initState();
    _connection = (widget.connection ?? ConnectivityService().connectionStream)
        .listen(
          (online) {
            if (mounted) setState(() => _noNetwork = !online);
          },
          // An unknown connection is not called offline.
          onError: (Object _) {},
        );
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _connection?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    final updatedAt = widget.updatedAt;
    final staleAfter = widget.staleAfter;
    final offline = widget.isOffline || _noNetwork;
    final stale =
        updatedAt != null &&
        staleAfter != null &&
        now.difference(updatedAt) > staleAfter;

    if (!offline && !stale && !widget.alwaysShow) {
      return const SizedBox.shrink();
    }

    final old = offline || stale;
    final color = old
        ? Colors.deepOrange.shade800
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final time = updatedAt == null
        ? 'Last updated: time not known'
        : 'Last updated ${relativeTime(updatedAt, now: now)}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            offline ? Icons.cloud_off : Icons.schedule,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              offline
                  ? 'Offline. $time'
                  : stale
                  ? '$time. It may be out of date.'
                  : time,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: old ? FontWeight.w600 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
