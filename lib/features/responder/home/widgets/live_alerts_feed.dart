// ResQFlood | First Responder | Home: Live Alerts feed
//
// RQF-366 / RQF-388: compact horizontal strip of real-time alerts
// (resident updates, verified road closures, hazard pins and panic alerts).
// Designed to be compact so it does not crowd the Requests/Home tabs.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../models/live_alert.dart';
import '../../../../models/panic_alert.dart';
import '../../../../services/live_alerts_service.dart';
import '../../../../services/panic_alert_service.dart';

class LiveAlertsFeed extends StatefulWidget {
  const LiveAlertsFeed({
    super.key,
    this.alerts,
    this.onOpenCase,
    this.maxHeight = 132,
  });

  /// Optional test hook: fixed alert stream.
  final Stream<List<LiveAlert>>? alerts;

  /// Called with the alert's requestId when a case alert is tapped.
  final ValueChanged<String?>? onOpenCase;

  final double maxHeight;

  @override
  State<LiveAlertsFeed> createState() => _LiveAlertsFeedState();
}

class _LiveAlertsFeedState extends State<LiveAlertsFeed> {
  late final LiveAlertsService _service = LiveAlertsService();
  late final Stream<List<LiveAlert>> _stream =
      widget.alerts ?? _service.watch();

  final Set<String> _seen = <String>{};
  bool _firstData = true;
  String? _currentUserId;
  final Set<String> _cancelling = <String>{};

  @override
  void initState() {
    super.initState();
    _currentUserId = PanicAlertService.instance.currentUserId;
  }

  String _timeAgo(DateTime time) {
    final diff = DateTime.now().difference(time.toLocal());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  void _notifyNew(List<LiveAlert> alerts) {
    final fresh = alerts.where((a) => !_seen.contains(a.id)).toList();
    _seen.addAll(alerts.map((a) => a.id));
    if (_firstData) {
      _firstData = false;
      return;
    }
    // Only vibrate for panic alerts from others.
    final hasNewPanic = fresh.any(
          (a) => a.type == LiveAlertType.panic && a.panic?.createdBy != _currentUserId,
    );
    if (hasNewPanic) {
      // ignore: avoid_print
      // HapticFeedback.vibrate(); // optional
    }
  }

  void _handleTap(LiveAlert alert) {
    if (alert.type == LiveAlertType.panic && alert.panic != null) {
      _showPanicSheet(alert.panic!);
      return;
    }

    if (alert.requestId != null && alert.requestId!.isNotEmpty) {
      if (widget.onOpenCase != null) {
        widget.onOpenCase!(alert.requestId);
      }
    } else {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            '${alert.title}: ${alert.message}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
  }

  Future<void> _cancelPanic(PanicAlert alert) async {
    setState(() => _cancelling.add(alert.id));
    String message;
    try {
      final outcome = await PanicAlertService.instance.cancel(alert.clientId);
      message = outcome == PanicCancelOutcome.cancelled
          ? 'Panic alert cancelled.'
          : 'No connection. The cancel will be sent when you reconnect.';
    } on PanicAlertException catch (error) {
      message = 'Could not cancel: ${error.message}';
    }
    if (!mounted) return;
    setState(() => _cancelling.remove(alert.id));
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  void _showPanicSheet(PanicAlert alert) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.sos, color: Colors.red),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PANIC · ${alert.displayName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                alert.hasLocation
                    ? '${alert.latitude!.toStringAsFixed(5)}, '
                    '${alert.longitude!.toStringAsFixed(5)}'
                    : 'Location not available',
              ),
              const SizedBox(height: 8),
              Text(
                'Triggered ${_timeAgo(alert.triggeredAt)}'
                    '${alert.isLastKnownLocation ? ' · last known location' : ''}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              if (alert.createdBy == _currentUserId)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _cancelling.contains(alert.id)
                        ? null
                        : () {
                      Navigator.pop(context);
                      _cancelPanic(alert);
                    },
                    icon: const Icon(Icons.close),
                    label: Text(
                      _cancelling.contains(alert.id)
                          ? 'Cancelling...'
                          : 'Cancel alert',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<LiveAlert>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const SizedBox.shrink();
        }

        final alerts = snapshot.data ?? const <LiveAlert>[];
        if (alerts.isEmpty) return const SizedBox.shrink();

        if (snapshot.hasData) _notifyNew(alerts);

        final textTheme = Theme.of(context).textTheme;
        final displayed = alerts.take(10).toList();

        return Container(
          key: const Key('live_alerts_feed'),
          height: widget.maxHeight,
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            border: Border(
              bottom: BorderSide(color: Colors.grey.shade200),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                child: Row(
                  children: [
                    const Icon(
                      Icons.campaign_outlined,
                      size: 16,
                      color: Color(0xFF1E3A5F),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Live Alerts',
                      style: textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1E3A5F),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E3A5F),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${alerts.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Tap an alert to open',
                      style: textTheme.labelSmall?.copyWith(
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  itemCount: displayed.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final alert = displayed[index];
                    return _AlertPillCard(
                      alert: alert,
                      timeAgo: _timeAgo(alert.timestamp),
                      onTap: () => _handleTap(alert),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AlertPillCard extends StatelessWidget {
  const _AlertPillCard({
    required this.alert,
    required this.timeAgo,
    required this.onTap,
  });

  final LiveAlert alert;
  final String timeAgo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = alert.color;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: alert.panic != null
            ? Key('panic_alert_${alert.panic!.id}')
            : ValueKey('live_alert_${alert.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 268,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.35)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(alert.icon, size: 14, color: color),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      alert.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    timeAgo,
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  alert.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: Colors.grey.shade800,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}