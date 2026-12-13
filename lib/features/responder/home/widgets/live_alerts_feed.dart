// ResQFlood | First Responder | Home: Real-time alerts feed
// RQF-361: Shows active panic alerts from my station in real time
// (Supabase Realtime on public.panic_alerts). Hidden when there are none.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../models/panic_alert.dart';
import '../../../../services/panic_alert_service.dart';

class LiveAlertsFeed extends StatefulWidget {
  const LiveAlertsFeed({
    super.key,
    this.service,
    this.alerts,
    this.currentUserId,
  });

  /// Defaults to [PanicAlertService.instance].
  final PanicAlertService? service;

  /// Test hook: a fixed stream instead of Supabase Realtime.
  final Stream<List<PanicAlert>>? alerts;

  /// Test hook: the signed-in member id.
  final String? currentUserId;

  @override
  State<LiveAlertsFeed> createState() => _LiveAlertsFeedState();
}

class _LiveAlertsFeedState extends State<LiveAlertsFeed> {
  late final PanicAlertService _service =
      widget.service ?? PanicAlertService.instance;
  late final Stream<List<PanicAlert>> _stream =
      widget.alerts ?? _service.watchStationAlerts();

  final Set<String> _seen = <String>{};
  bool _firstData = true;
  final Set<String> _cancelling = <String>{};

  String? get _me => widget.currentUserId ?? _service.currentUserId;

  void _notifyNew(List<PanicAlert> alerts) {
    final fresh = alerts.where((a) => !_seen.contains(a.id)).toList();
    _seen.addAll(alerts.map((a) => a.id));
    if (_firstData) {
      _firstData = false;
      return;
    }
    if (fresh.any((a) => a.createdBy != _me)) {
      HapticFeedback.vibrate();
    }
  }

  Future<void> _openMap(PanicAlert alert) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query='
      '${alert.latitude},${alert.longitude}',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              'Could not open maps. Location: '
              '${alert.latitude}, ${alert.longitude}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _cancel(PanicAlert alert) async {
    setState(() => _cancelling.add(alert.id));
    String message;
    try {
      final outcome = await _service.cancel(alert.clientId);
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

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PanicAlert>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _ErrorStrip(error: snapshot.error);
        }
        final alerts = snapshot.data ?? const <PanicAlert>[];
        if (snapshot.hasData) _notifyNew(alerts);
        if (alerts.isEmpty) return const SizedBox.shrink();

        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: ListView.builder(
            key: const Key('live_alerts_feed'),
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            itemCount: alerts.length,
            itemBuilder: (context, index) {
              final alert = alerts[index];
              final mine = alert.createdBy == _me;
              return _PanicAlertCard(
                alert: alert,
                mine: mine,
                cancelling: _cancelling.contains(alert.id),
                onOpenMap: alert.hasLocation ? () => _openMap(alert) : null,
                onCancel: mine ? () => _cancel(alert) : null,
              );
            },
          ),
        );
      },
    );
  }
}

class _PanicAlertCard extends StatelessWidget {
  const _PanicAlertCard({
    required this.alert,
    required this.mine,
    required this.cancelling,
    this.onOpenMap,
    this.onCancel,
  });

  final PanicAlert alert;
  final bool mine;
  final bool cancelling;
  final VoidCallback? onOpenMap;
  final VoidCallback? onCancel;

  String _ago(DateTime time) {
    final diff = DateTime.now().toUtc().difference(time.toUtc());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    return '${diff.inHours} h ago';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final who = mine
        ? 'You sent a panic alert'
        : '${alert.displayName}'
              '${(alert.memberCode ?? '').isNotEmpty ? ' (${alert.memberCode})' : ''}'
              ' needs backup';

    final where = alert.hasLocation
        ? '${alert.latitude!.toStringAsFixed(5)}, '
              '${alert.longitude!.toStringAsFixed(5)}'
              '${alert.accuracyMeters != null ? ' (±${alert.accuracyMeters!.round()} m)' : ''}'
              '${alert.isLastKnownLocation ? ' · last known' : ''}'
        : 'Location not available';

    return Card(
      key: Key('panic_alert_${alert.id}'),
      color: colors.errorContainer,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sos, color: colors.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'PANIC · $who',
                    style: text.titleSmall?.copyWith(
                      color: colors.onErrorContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  _ago(alert.triggeredAt),
                  style: text.labelSmall?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              where,
              style: text.bodySmall?.copyWith(color: colors.onErrorContainer),
            ),
            if (alert.status == PanicAlertStatus.acknowledged)
              Text(
                'Acknowledged',
                style: text.labelSmall?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            // Wrap, not Row: on a narrow screen the buttons go to a
            // second line instead of overflowing.
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                if (onOpenMap != null)
                  TextButton.icon(
                    onPressed: onOpenMap,
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: const Text('Open map'),
                  ),
                if (onCancel != null)
                  TextButton.icon(
                    key: Key('panic_feed_cancel_${alert.id}'),
                    onPressed: cancelling ? null : onCancel,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Cancel alert'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorStrip extends StatelessWidget {
  const _ErrorStrip({required this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('live_alerts_error'),
      width: double.infinity,
      color: colors.surfaceContainerHigh,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        'Live alerts unavailable. Check your connection.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}