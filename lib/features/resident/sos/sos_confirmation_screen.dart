import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_routes.dart';
import '../../../models/offline_item.dart';
import '../../../services/offline_queue_service.dart';
import '../../../services/sos_service.dart';
import '../../../core/tr.dart';

class SosConfirmationScreen extends StatefulWidget {
  const SosConfirmationScreen({
    super.key,
    this.itemsStream,
    this.loadItems,
    this.initialResult,
  });

  @visibleForTesting
  final Stream<List<OfflineItem>>? itemsStream;

  @visibleForTesting
  final Future<List<OfflineItem>> Function()? loadItems;

  @visibleForTesting
  final SosSubmissionResult? initialResult;

  @override
  State<SosConfirmationScreen> createState() => _SosConfirmationScreenState();
}

class _SosConfirmationScreenState extends State<SosConfirmationScreen> {
  SosSubmissionResult? _result;
  StreamSubscription<List<OfflineItem>>? _queueSubscription;

  bool _initialized = false;
  bool _confirmed = false;
  int _queueRevision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_initialized) return;
    _initialized = true;

    final arguments = ModalRoute.of(context)?.settings.arguments;
    _result =
        widget.initialResult ??
        (arguments is SosSubmissionResult ? arguments : null);

    _confirmed = _result?.isQueued == false;

    if (_result == null || _confirmed) return;

    final stream =
        widget.itemsStream ?? OfflineQueueService.instance.itemsStream;

    _queueSubscription = stream.listen(_handleQueueUpdate);
    _loadInitialQueueState();
  }

  Future<void> _loadInitialQueueState() async {
    final revisionAtStart = _queueRevision;

    final loader = widget.loadItems ?? OfflineQueueService.instance.getAllItems;

    try {
      final items = await loader();

      if (!mounted || revisionAtStart != _queueRevision) return;

      _applyQueueItems(items);
    } catch (_) {
      // A local queue read failure must not be presented as confirmation.
    }
  }

  void _handleQueueUpdate(List<OfflineItem> items) {
    _queueRevision++;
    _applyQueueItems(items);
  }

  void _applyQueueItems(List<OfflineItem> items) {
    final result = _result;
    if (result == null || _confirmed) return;

    final matchingItem = items.where(
      (item) => item.requestType == 'sos' && item.clientId == result.id,
    );

    if (matchingItem.isEmpty) return;

    final item = matchingItem.first;

    if (item.status == OfflineItemStatus.synced) {
      setState(() {
        _confirmed = true;
      });
    }
  }

  @override
  void dispose() {
    _queueSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final queued = !_confirmed;

    return Scaffold(
      appBar: AppBar(
        title: const TrText('Rescue request'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            Icon(
              queued ? Icons.cloud_upload_outlined : Icons.check_circle_outline,
              size: 80,
              color: queued ? Colors.orange.shade800 : Colors.green,
            ),
            const SizedBox(height: 24),
            Text(
              queued
                  ? 'Saved — confirmation pending'
                  : 'Request received by server',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Text(
              queued
                  ? 'Your request is saved on this device. Server receipt '
                        'has not been confirmed. It will be retried while '
                        'you are signed in and the app is running.'
                  : 'The ResQFlood server confirmed your request. '
                        'This does not mean a responder has been assigned.',
              textAlign: TextAlign.center,
            ),
            if (result != null) ...[
              const SizedBox(height: 24),
              const TrText(
                'Case ID',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SelectableText(result.id, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const TrText(
                'Use this same case ID when contacting responders.',
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.shell,
                  (_) => false,
                );
              },
              child: const TrText('Return to Home'),
            ),
            if (!queued)
              TextButton(
                onPressed: () {
                  Navigator.pushNamed(context, AppRoutes.activeRequest);
                },
                child: const TrText('View active request'),
              ),
          ],
        ),
      ),
    );
  }
}
