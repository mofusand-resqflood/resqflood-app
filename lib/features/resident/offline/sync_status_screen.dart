import 'dart:async';
 
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../../../models/offline_item.dart';
import '../../../models/sos_request.dart';
import '../../../services/offline_queue_service.dart';
import '../../../services/sync_service.dart';
import 'widgets/offline_queue_list.dart';
 
class SyncStatusScreen extends StatefulWidget {
  const SyncStatusScreen({
    super.key,
    this.residentId,
    this.itemsLoader,
    this.itemsStream,
    this.acknowledgedLoader,
    this.syncRunner,
  });
 
  /// RQF-330: the app leaves these null. Tests pass fakes so the screen can be
  /// checked without Supabase or the device database.
  final String? residentId;
  final Future<List<OfflineItem>> Function()? itemsLoader;
  final Stream<List<OfflineItem>>? itemsStream;
  final Future<List<SosRequest>> Function(String residentId)?
  acknowledgedLoader;
  final Future<void> Function()? syncRunner;
 
  @override
  State<SyncStatusScreen> createState() => _SyncStatusScreenState();
}
 
class _SyncStatusScreenState extends State<SyncStatusScreen> {
  OfflineQueueService get _queueService => OfflineQueueService.instance;
  SyncService get _syncService => SyncService.instance;
 
  bool get _usesFakes =>
      widget.itemsLoader != null ||
      widget.itemsStream != null ||
      widget.acknowledgedLoader != null ||
      widget.syncRunner != null;
 
  List<OfflineItem> _waitingItems = [];
  List<SosRequest> _acknowledgedRequests = [];
 
  StreamSubscription<List<OfflineItem>>? _queueSubscription;
  StreamSubscription<bool>? _syncingSubscription;
 
  bool _loadingQueue = true;
  bool _loadingAcknowledged = true;
  bool _syncing = false;
  String? _acknowledgedError;
 
  @override
  void initState() {
    super.initState();
 
    _syncing = widget.syncRunner == null && _syncService.isSyncing;
 
    _queueSubscription = (widget.itemsStream ?? _queueService.itemsStream)
        .listen((items) {
          if (!mounted) return;
          _updateQueue(items);
        });
 
    // The app also syncs by itself when the connection returns. Follow that
    // so the button does not stay on "Syncing..." after it has finished.
    if (widget.syncRunner == null && !_usesFakes) {
      _syncingSubscription = _syncService.isSyncingStream.listen((value) {
        if (!mounted) return;
        setState(() => _syncing = value);
        if (!value) unawaited(_refresh());
      });
    }
 
    unawaited(_loadQueue());
    unawaited(_loadAcknowledgedRequests());
    if (!_usesFakes) unawaited(_queueService.refreshQueueCount());
  }
 
  String? _currentResidentId() {
    if (widget.residentId != null) return widget.residentId;
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }
 
  void _updateQueue(List<OfflineItem> items) {
    final residentId = _currentResidentId();
 
    setState(() {
      _waitingItems = items.where((item) {
        final isWaiting =
            item.status == OfflineItemStatus.pending ||
            item.status == OfflineItemStatus.failed ||
            item.status == OfflineItemStatus.syncing;
 
        if (!isWaiting || residentId == null) return false;
 
        // Never display another account's queued submissions.
        return OfflineQueueService.ownerIdOf(item) == residentId;
      }).toList();
 
      _loadingQueue = false;
    });
  }
 
  Future<void> _loadQueue() async {
    try {
      final items = await (widget.itemsLoader ?? _queueService.getAllItems)();
      if (!mounted) return;
      _updateQueue(items);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingQueue = false);
    }
  }
 
  Future<void> _loadAcknowledgedRequests() async {
    if (mounted) {
      setState(() {
        _loadingAcknowledged = true;
        _acknowledgedError = null;
      });
    }
 
    try {
      final residentId = _currentResidentId();
 
      if (residentId == null) {
        if (!mounted) return;
        setState(() {
          _acknowledgedRequests = [];
          _loadingAcknowledged = false;
        });
        return;
      }
 
      final List<SosRequest> requests;
      final loader = widget.acknowledgedLoader;
      if (loader != null) {
        requests = await loader(residentId);
      } else {
        final rows = await Supabase.instance.client
            .from('requests')
            .select()
            .eq('resident_id', residentId)
            .eq('status', 'acknowledged')
            .order('created_at', ascending: false);
 
        requests = (rows as List)
            .map(
              (row) => SosRequest.fromJson(
                Map<String, dynamic>.from(row as Map),
              ),
            )
            .toList();
      }
 
      if (!mounted) return;
      setState(() {
        _acknowledgedRequests = requests;
        _loadingAcknowledged = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _acknowledgedError =
            'Acknowledged requests could not be loaded. Pull down to retry.';
        _loadingAcknowledged = false;
      });
    }
  }
 
  Future<void> _refresh() async {
    await Future.wait([
      _loadQueue(),
      _loadAcknowledgedRequests(),
      if (!_usesFakes) _queueService.refreshQueueCount(),
    ]);
  }
 
  Future<void> _syncNow() async {
    if (_syncing) return;
 
    setState(() => _syncing = true);
 
    try {
      await (widget.syncRunner ?? _syncService.syncPendingItems)();
      await _refresh();
 
      if (!mounted) return;
 
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sync check completed.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
 
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sync could not be completed. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _syncing = widget.syncRunner == null && _syncService.isSyncing;
        });
      }
    }
  }
 
  @override
  void dispose() {
    unawaited(_queueSubscription?.cancel());
    unawaited(_syncingSubscription?.cancel());
    super.dispose();
  }
 
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
 
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync Status'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      _waitingItems.isEmpty
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_upload_outlined,
                      size: 34,
                      color: _waitingItems.isEmpty
                          ? Colors.green.shade700
                          : colors.primary,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _waitingItems.isEmpty
                                ? 'All caught up'
                                : '${_waitingItems.length} item(s) waiting to send',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Your saved submissions will be sent when a connection is available.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: _syncing ? null : _syncNow,
                icon: _syncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
                label: Text(_syncing ? 'Syncing...' : 'Sync Now'),
              ),
            ),
            const SizedBox(height: 24),
            _SectionHeading(
              title: 'Acknowledged',
              count: _acknowledgedRequests.length,
            ),
            const SizedBox(height: 10),
            if (_loadingAcknowledged)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_acknowledgedError != null)
              Card(
                child: ListTile(
                  leading: Icon(Icons.cloud_off, color: colors.error),
                  title: Text(_acknowledgedError!),
                  trailing: IconButton(
                    tooltip: 'Retry',
                    onPressed: _loadAcknowledgedRequests,
                    icon: const Icon(Icons.refresh),
                  ),
                ),
              )
            else if (_acknowledgedRequests.isEmpty)
              const _EmptyMessage(
                icon: Icons.inbox_outlined,
                message: 'No acknowledged requests yet.',
              )
            else
              ..._acknowledgedRequests.map(
                (request) => _AcknowledgedRequestCard(request: request),
              ),
            const SizedBox(height: 24),
            _SectionHeading(
              title: 'Waiting to Send',
              count: _waitingItems.length,
            ),
            const SizedBox(height: 10),
            if (_loadingQueue)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              )
            else
              OfflineQueueList(items: _waitingItems),
          ],
        ),
      ),
    );
  }
}
 
class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.count,
  });
 
  final String title;
  final int count;
 
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Text(
          '$count',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
 
class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({
    required this.icon,
    required this.message,
  });
 
  final IconData icon;
  final String message;
 
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.outline),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}
 
class _AcknowledgedRequestCard extends StatelessWidget {
  const _AcknowledgedRequestCard({
    required this.request,
  });
 
  final SosRequest request;
 
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.green.withValues(alpha: 0.12),
          child: Icon(
            Icons.check_circle_outline,
            color: Colors.green.shade700,
          ),
        ),
        title: Text(
          request.emergencyType,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(request.statusLabel),
              if (request.description.trim().isNotEmpty)
                Text(request.description),
              const SizedBox(height: 4),
              Text(
                'Submitted ${_formatDate(request.createdAt)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        trailing: Icon(
          Icons.verified,
          color: Colors.green.shade700,
        ),
        isThreeLine: true,
      ),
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
 