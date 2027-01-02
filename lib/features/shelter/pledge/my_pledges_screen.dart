// ResQFlood | Shelter Manager | Pledge: Pledge list and status
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/aid_pledge.dart';
import '../../../services/pledge_service.dart';

/// RQF-429: the shelter's aid pledges with a live status chip.
///
/// Offered: sent by the manager, waiting for the Command Center.
/// Accepted: approved (for the demo see `docs/pledge-approval-demo.md`).
/// Delivered: set by the database when proof of delivery is saved.
class MyPledgesScreen extends StatefulWidget {
  const MyPledgesScreen({super.key, this.pledgeService});

  /// Tests pass a fake. The app uses [PledgeService.instance].
  final PledgeService? pledgeService;

  @override
  State<MyPledgesScreen> createState() => _MyPledgesScreenState();
}

class _MyPledgesScreenState extends State<MyPledgesScreen> {
  StreamSubscription<List<AidPledge>>? _subscription;

  /// Null until the first rows arrive.
  List<AidPledge>? _pledges;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    unawaited(_subscription?.cancel());
    final service = widget.pledgeService ?? PledgeService.instance;
    _subscription = service.watchPledges().listen(
      (pledges) {
        if (!mounted) return;
        setState(() {
          _pledges = pledges;
          _hasError = false;
        });
      },
      onError: (Object _) {
        // Keep the last list on screen. The banner says it may be old.
        if (mounted) setState(() => _hasError = true);
      },
    );
  }

  void _retry() {
    setState(() => _hasError = false);
    _listen();
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('my_pledges_screen'),
      appBar: AppBar(title: const Text('My Pledges')),
      body: Column(
        children: [
          if (_hasError) _ErrorBanner(onRetry: _retry),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    final pledges = _pledges;
    if (pledges == null) {
      return _hasError
          ? const SizedBox.shrink()
          : const Center(child: CircularProgressIndicator());
    }
    if (pledges.isEmpty) {
      return const Center(
        key: Key('my_pledges_empty'),
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No pledges yet. Create one with the + button on Home.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      key: const Key('my_pledges_list'),
      padding: const EdgeInsets.all(16),
      itemCount: pledges.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) => _PledgeCard(pledge: pledges[index]),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: const Key('my_pledges_error'),
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: [
            Icon(Icons.cloud_off, color: colors.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Live updates stopped. Statuses may be old.',
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
            TextButton(
              key: const Key('my_pledges_retry'),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PledgeCard extends StatelessWidget {
  const _PledgeCard({required this.pledge});

  final AidPledge pledge;

  String get _quantityText =>
      pledge.quantity == pledge.quantity.roundToDouble()
          ? pledge.quantity.toInt().toString()
          : pledge.quantity.toString();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final createdAt = pledge.createdAt;

    return Card(
      key: Key('my_pledge_card_${pledge.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${pledge.aidType} ($_quantityText ${pledge.unit})',
                    style: theme.textTheme.titleSmall,
                  ),
                  // Pledges made before RQF-427 have no destination or
                  // delivery time, so the line is hidden for them.
                  if (pledge.destinationPps.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${pledge.destinationPps} · '
                      '${DateFormat('d MMM, h:mm a').format(pledge.deliveryTime)}',
                      style: small,
                    ),
                  ],
                  // RQF-443: why a dispatcher or team lead said no.
                  if (pledge.rejectionReason != null) ...[
                    const SizedBox(height: 4),
                    Text('Reason: ${pledge.rejectionReason}', style: small),
                  ],
                  if (createdAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Pledged ${DateFormat('d MMM, h:mm a').format(createdAt)}',
                      style: small,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            _StatusChip(
              key: Key('my_pledge_status_${pledge.id}'),
              status: pledge.status,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color) = switch (status) {
      AidPledge.statusOffered => (Icons.hourglass_top, Colors.orange.shade900),
      AidPledge.statusAccepted => (Icons.thumb_up, Colors.blue.shade800),
      AidPledge.statusDelivered => (Icons.check_circle, Colors.green.shade800),
      AidPledge.statusRejected => (Icons.block, Colors.red.shade800),
      _ => (Icons.cancel, Colors.grey.shade700),
    };
    return Chip(
      avatar: Icon(icon, size: 18, color: Colors.white),
      label: Text(status),
      labelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
      backgroundColor: color,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}
