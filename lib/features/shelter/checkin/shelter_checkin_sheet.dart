// ResQFlood | Shelter Manager | Check-in: Scan and check in (RQF-430)
// RQF-431: check in, check out, live occupancy and flag need.
// RQF-437: works with a weak signal. See _queueMove and _OfflineQueueCard.
// RQF-440: manual household ID lookup and aid distribution log.
// RQF-448: privacy-safe household shelter status lookup.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/household.dart';
import '../../../models/offline_item.dart';
import '../../../models/shelter.dart';
import '../../../services/household_service.dart';
import '../../../services/local_database.dart';
import '../../../services/occupancy_service.dart';
import '../../../services/offline_queue_service.dart';
import '../../../services/sync_service.dart';
import 'widgets/aid_distribution_sheet.dart';
import 'widgets/checkin_actions_bar.dart';
import 'widgets/flag_need_sheet.dart';
import 'widgets/manual_household_form.dart';
import 'widgets/household_result_card.dart';
import 'widgets/qr_scanner_view.dart';

class ShelterCheckinSheet extends StatefulWidget {
  const ShelterCheckinSheet({
    super.key,
    HouseholdService? householdService,
    this.occupancyService,
    this.queueService,
    this.syncService,
    this.currentUserId,
  }) : _householdService = householdService;

  final HouseholdService? _householdService;

  /// Tests pass a fake service. The app uses the real one.
  final OccupancyService? occupancyService;

  // RQF-437: tests pass their own. The app uses the shared ones.
  final OfflineQueueService? queueService;
  final SyncService? syncService;
  final String? Function()? currentUserId;

  @override
  State<ShelterCheckinSheet> createState() => _ShelterCheckinSheetState();
}

class _ShelterCheckinSheetState extends State<ShelterCheckinSheet> {
  final _manualCodeController = TextEditingController();

  late final HouseholdService _service;
  late final OccupancyService _occupancy;
  StreamSubscription<Shelter?>? _shelterSubscription;
  Shelter? _shelter;
  Household? _household;
  String? _message;
  bool _loading = false;
  bool _completed = false;
  List<String> _pendingScans = [];

  // RQF-437
  static const Duration _requestTimeout = Duration(seconds: 12);
  late final OfflineQueueService _queue;
  late final SyncService _sync;
  StreamSubscription<List<OfflineItem>>? _queueSubscription;

  /// Check-ins and check-outs that are not sent yet, oldest first.
  List<OfflineItem> _waiting = [];

  /// The last request did not reach the server.
  bool _offline = false;

  /// The household was scanned offline and its details are not on this phone.
  bool _detailsMissing = false;

  @override
  void initState() {
    super.initState();
    _service = widget._householdService ?? HouseholdService();
    _occupancy = widget.occupancyService ?? OccupancyService();
    _queue = widget.queueService ?? OfflineQueueService.instance;
    _sync = widget.syncService ?? SyncService.instance;
    _queueSubscription = _queue.itemsStream.listen(_showWaiting);
    _loadWaiting();
    _refreshPendingCount();
    _shelterSubscription = _occupancy.watchMyShelter().listen(
      (shelter) {
        if (!mounted) return;
        setState(() {
          _shelter = shelter;
          // RQF-437: a live count means that the signal is back.
          if (shelter != null) _offline = false;
        });
      },
      // An old count could be wrong, so none is shown until it is live again.
      onError: (_) {
        if (mounted) setState(() => _shelter = null);
      },
    );
  }

  @override
  void dispose() {
    _manualCodeController.dispose();
    _shelterSubscription?.cancel();
    _queueSubscription?.cancel();
    super.dispose();
  }

  String? get _userId {
    try {
      final currentUserId = widget.currentUserId;
      return currentUserId != null
          ? currentUserId()
          : Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  void _showWaiting(List<OfflineItem> items) {
    final userId = _userId;
    if (!mounted || userId == null) return;
    setState(() {
      _waiting = items
          .where((item) => ShelterOfflineQueue.isWaiting(item, userId))
          .toList();
    });
  }

  Future<void> _loadWaiting() async {
    try {
      _showWaiting(await _queue.getAllItems());
    } catch (_) {
      // The queue sends its items again after the next change.
    }
  }

  /// Keeps the household on this phone for the next offline scan.
  Future<void> _remember(Household household, {required bool checkedIn}) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await LocalDatabase.instance.rememberShelterHousehold(
        userId,
        household,
        checkedIn: checkedIn,
      );
    } catch (_) {
      // Only the offline copy is missing. The check-in itself is not changed.
    }
  }

  /// The household from this phone, or only its ID when it is not saved here.
  Future<({Household household, bool saved})> _findOffline(String code) async {
    Household? household;
    try {
      final snapshot = await LocalDatabase.instance.readShelterHouseholds(
        _userId ?? '',
      );
      household = snapshot.households[code];
    } catch (_) {
      household = null;
    }
    return (
      household: household ?? Household(code: code, peopleCount: 0),
      saved: household != null,
    );
  }

  /// A waiting check-in or check-out is newer than the saved details.
  Household _withWaiting(Household household) {
    final inside = ShelterOfflineQueue.queuedPresence(_waiting, household.code);
    if (inside == null || inside == household.alreadyCheckedIn) {
      return household;
    }
    return Household(
      code: household.code,
      peopleCount: household.peopleCount,
      residentName: household.residentName,
      elderly: household.elderly,
      adults: household.adults,
      children: household.children,
      infants: household.infants,
      disabled: household.disabled,
      medicalNotes: household.medicalNotes,
      mobilityNotes: household.mobilityNotes,
      alreadyCheckedIn: inside,
    );
  }

  Future<void> _refreshPendingCount() async {
    try {
      final pending = await _service.getPendingScans();
      if (mounted) {
        setState(() => _pendingScans = pending);
      }
    } catch (_) {
      // Pending scans are unavailable until the service is initialized.
      if (mounted) setState(() => _pendingScans = []);
    }
  }

  /// RQF-440: looks up a household ID that the manager typed.
  void _findTyped() {
    final typed = _manualCodeController.text.trim();
    if (typed.isEmpty) return;
    final code = Household.parseCode(typed);
    if (code == null) {
      setState(() => _message = 'Enter the household ID like HH-8402.');
      return;
    }
    _manualCodeController.clear();
    _onScanned(code);
  }

  Future<void> _onScanned(String code) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _household = null;
      _message = 'Looking up household $code...';
      _completed = false;
    });

    try {
      final found = await _service.findByCode(code).timeout(_requestTimeout);
      unawaited(_remember(found, checkedIn: found.alreadyCheckedIn));

      if (!mounted) return;
      final household = _withWaiting(found);
      setState(() {
        _offline = false;
        _detailsMissing = false;
        _household = household;
        _message = household.alreadyCheckedIn
            ? null
            : 'Household found. Review the details before confirming.';
      });
    } catch (error) {
      final networkFailure = _isLikelyNetworkError(error);

      if (networkFailure) {
        try {
          await _service.savePendingScan(code);
          await _refreshPendingCount();
        } catch (_) {
          // The scan remains unverified and is not treated as a check-in.
        }
      }

      final offline = networkFailure ? await _findOffline(code) : null;

      if (!mounted) return;
      setState(() {
        _offline = networkFailure;
        if (offline != null) {
          _household = _withWaiting(offline.household);
          _detailsMissing = !offline.saved;
        }
        _message = networkFailure
            ? 'Network unavailable. Scan saved for later verification. '
                  'The household has NOT been checked in or out yet. '
                  'Use the buttons above to save it on this phone. It is sent '
                  'when the signal is back.'
            : 'Household lookup failed: ${_errorText(error)}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _errorText(Object error) =>
      error is PostgrestException ? error.message : '$error';

  bool _isLikelyNetworkError(Object error) {
    if (error is TimeoutException) return true;

    final type = error.runtimeType.toString().toLowerCase();
    final message = error.toString().toLowerCase();

    if (type.contains('postgrest') ||
        type.contains('auth') ||
        type.contains('format') ||
        type.contains('permission')) {
      return false;
    }

    return type.contains('socket') ||
        type.contains('clientexception') ||
        type.contains('timeoutexception') ||
        message.contains('failed host lookup') ||
        message.contains('network is unreachable') ||
        message.contains('connection refused') ||
        message.contains('connection reset') ||
        message.contains('failed to fetch') ||
        message.contains('xmlhttprequest error') ||
        message.contains('timed out');
  }

  Future<void> _retryPendingScan(String code) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _message = 'Looking up household $code again...';
      _household = null;
    });

    try {
      final found = await _service.findByCode(code).timeout(_requestTimeout);
      unawaited(_remember(found, checkedIn: found.alreadyCheckedIn));

      if (!mounted) return;
      final household = _withWaiting(found);

      if (household.alreadyCheckedIn) {
        await _service.removePendingScan(code);
        await _refreshPendingCount();
      }

      if (!mounted) return;
      setState(() {
        _offline = false;
        _detailsMissing = false;
        _household = household;
        _message = household.alreadyCheckedIn
            ? null
            : 'Household found. Review the details before confirming.';
      });
    } catch (error) {
      if (!mounted) return;

      if (!_isLikelyNetworkError(error)) {
        await _service.removePendingScan(code);
        await _refreshPendingCount();
        if (!mounted) return;
      }

      setState(() {
        _message = _isLikelyNetworkError(error)
            ? 'Still offline. This scan remains pending.'
            : 'Saved scan rejected and removed: ${_errorText(error)}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkInOrOut({required bool checkIn}) async {
    final household = _household;
    if (household == null || _loading) return;
    final code = household.code;
    final action = checkIn ? 'Check-in' : 'Check-out';

    setState(() {
      _loading = true;
      _message = '$action in progress...';
    });

    try {
      // RQF-437: when others are waiting, this one waits behind them.
      if (_offline || _waiting.isNotEmpty) {
        await _queueMove(household, checkIn: checkIn);
        return;
      }

      final OccupancyChange change;
      try {
        change =
            await (checkIn
                    ? _occupancy.checkIn(code)
                    : _occupancy.checkOut(code))
                .timeout(_requestTimeout);
      } catch (error) {
        if (!_isLikelyNetworkError(error)) rethrow;
        // If the server did save it, sending it again changes nothing.
        await _queueMove(household, checkIn: checkIn);
        return;
      }
      unawaited(_remember(household, checkedIn: checkIn));
      unawaited(_sync.clearShelterConflicts(code).catchError((Object _) {}));
      await _service.removePendingScan(code);
      await _refreshPendingCount();

      if (!mounted) return;
      setState(() {
        _completed = true;
        _household = null;
        _message =
            '$action completed successfully. Household ID: $code\n'
            'People in the shelter now: ${change.currentOccupancy}';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '$action was not completed: ${_errorText(error)}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// RQF-437: saves the check-in or check-out in the offline queue.
  Future<void> _queueMove(Household household, {required bool checkIn}) async {
    final userId = _userId;
    if (userId == null) throw StateError('Please sign in again.');

    final code = household.code;
    final people = household.peopleCount;
    if (checkIn) {
      await _queue.queueShelterCheckIn(
        userId: userId,
        code: code,
        peopleCount: people,
      );
    } else {
      await _queue.queueShelterCheckOut(
        userId: userId,
        code: code,
        peopleCount: people,
      );
    }
    await _service.removePendingScan(code);
    await _refreshPendingCount();

    if (!mounted) return;
    setState(() {
      _completed = true;
      _household = null;
      _message =
          '${checkIn ? 'Check-in' : 'Check-out'} of $code is saved on this '
          'phone and waits for the signal.'
          '${checkIn ? ' The capacity is checked again when it is sent.' : ''}';
    });
  }

  Future<void> _retryConflict(ShelterSyncConflict conflict) async {
    try {
      await _sync.retryShelterConflict(conflict);
    } catch (error) {
      if (!mounted) return;
      setState(() => _message = 'Could not try again: ${_errorText(error)}');
    }
  }

  Future<void> _dismissConflict(ShelterSyncConflict conflict) async {
    try {
      await _sync.dismissShelterConflict(conflict);
    } catch (error) {
      if (!mounted) return;
      setState(() => _message = 'Could not remove it: ${_errorText(error)}');
    }
  }

  Future<void> _flagNeed() async {
    final sent = await FlagNeedSheet.show(context, _occupancy);
    if (sent != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Urgent need sent to Command.')),
    );
  }

  void _scanAnother() {
    setState(() {
      _household = null;
      _message = null;
      _completed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final household = _household;
    final pendingCount = _pendingScans.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Household Check-in'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Badge(
                isLabelVisible: pendingCount > 0,
                label: Text('$pendingCount'),
                child: const Icon(Icons.cloud_upload_outlined),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          // Room at the bottom, so the + button never covers the last button.
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            ValueListenableBuilder<List<ShelterSyncConflict>>(
              valueListenable: _sync.shelterConflicts,
              builder: (context, conflicts, _) => Column(
                children: [
                  for (final conflict in conflicts)
                    _ConflictCard(
                      conflict: conflict,
                      onRetry: () => _retryConflict(conflict),
                      onDismiss: () => _dismissConflict(conflict),
                    ),
                ],
              ),
            ),
            if (_waiting.isNotEmpty) _OfflineQueueCard(items: _waiting),
            if (pendingCount > 0)
              Card(
                color: Colors.orange.withValues(alpha: 0.12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.cloud_off,
                          color: Colors.deepOrange,
                        ),
                        title: Text('$pendingCount pending scan(s)'),
                        subtitle: const Text(
                          'Not verified or checked in. Retry when online.',
                        ),
                      ),
                      for (final code in _pendingScans)
                        ListTile(
                          dense: true,
                          title: Text(code),
                          trailing: TextButton(
                            onPressed: _loading
                                ? null
                                : () => _retryPendingScan(code),
                            child: const Text('Retry'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            // RQF-448: privacy-safe cross-shelter lookup by anonymous ID.
            HouseholdStatusLookupCard(service: _service),
            if (household == null && !_completed) ...[
              const SizedBox(height: 8),
              const Text(
                'Scan household QR pass',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              QrScannerView(onScanned: _onScanned, enabled: !_loading),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manualCodeController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Or enter household ID',
                        hintText: 'e.g. HH-8402',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _findTyped(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _loading ? null : _findTyped,
                    child: const Text('Find'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _loading
                  ? null
                  : () async {
                      final created = await ManualHouseholdForm.show(
                        context,
                        _service,
                      );
                      if (created == null || !mounted) return;
                      _manualCodeController.text = created.code;
                      await _onScanned(created.code);
                    },
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Register household manually'),
            ),
            if (_loading) ...[
              const SizedBox(height: 20),
              const Center(child: CircularProgressIndicator()),
            ],
            if (household != null) ...[
              const SizedBox(height: 20),
              if (_detailsMissing)
                _DetailsMissingCard(code: household.code)
              else
                HouseholdResultCard(household: household),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _loading
                    ? null
                    : () => AidDistributionSheet.show(
                        context,
                        householdCode: household.code,
                      ),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Log Aid Handout'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _loading ? null : _scanAnother,
                child: const Text('Cancel and scan another'),
              ),
            ],
            const SizedBox(height: 16),
            CheckinActionsBar(
              // Offline, the last count can be old. It is checked on sync.
              shelter: _offline ? null : _shelter,
              household: household,
              busy: _loading,
              onCheckIn: () => _checkInOrOut(checkIn: true),
              onCheckOut: () => _checkInOrOut(checkIn: false),
              onFlagNeed: _flagNeed,
            ),
            if (_message != null) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: _completed && !_offline ? Colors.green : null,
                    ),
                  ),
                ),
              ),
            ],
            if (_completed) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _scanAnother,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan next household'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// RQF-448: Privacy-safe lookup returning only shelter name and check-in
/// status for an anonymous household ID (e.g. HH-8402).
class HouseholdStatusLookupCard extends StatefulWidget {
  const HouseholdStatusLookupCard({super.key, this.service});

  final HouseholdService? service;

  @override
  State<HouseholdStatusLookupCard> createState() =>
      _HouseholdStatusLookupCardState();
}

class _HouseholdStatusLookupCardState extends State<HouseholdStatusLookupCard> {
  final _controller = TextEditingController();
  late final HouseholdService _service;

  bool _loading = false;
  String? _error;
  HouseholdShelterStatus? _result;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? HouseholdService();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final code = _controller.text.trim().toUpperCase();
    if (code.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });

    try {
      final status = await _service.lookupShelterStatus(code);
      if (!mounted) return;
      setState(() => _result = status);
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Lookup failed. Check your internet connection.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('household_status_lookup_card'),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Check Household Shelter Status',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('household_lookup_input'),
                    controller: _controller,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      hintText: 'e.g. HH-8402',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  key: const Key('household_lookup_button'),
                  onPressed: _loading ? null : _search,
                  child: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Lookup'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            if (_result != null) ...[
              const SizedBox(height: 12),
              _StatusBanner(result: _result!),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.result});

  final HouseholdShelterStatus result;

  @override
  Widget build(BuildContext context) {
    final (
      Color color,
      IconData icon,
      String title,
      String subtitle,
    ) = switch (result.status) {
      'checked_in' => (
        Colors.green,
        Icons.check_circle_outline,
        '${result.householdCode}: Checked In',
        'Shelter: ${result.shelterName ?? 'Unknown'}',
      ),
      'checked_out' => (
        Colors.orange,
        Icons.logout,
        '${result.householdCode}: Checked Out',
        'Last shelter: ${result.shelterName ?? 'Unknown'}',
      ),
      'not_checked_in' => (
        Colors.blueGrey,
        Icons.info_outline,
        '${result.householdCode}: Not Checked In',
        'No check-in found in your district.',
      ),
      _ => (
        Colors.red,
        Icons.help_outline,
        '${result.householdCode}: Not Found',
        'No household registered with this code.',
      ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.bold, color: color),
                ),
                Text(subtitle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// RQF-437: a queued item that the server refused, for example because the
/// shelter became full.
class _ConflictCard extends StatelessWidget {
  const _ConflictCard({
    required this.conflict,
    required this.onRetry,
    required this.onDismiss,
  });

  final ShelterSyncConflict conflict;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      key: Key('shelter_conflict_${conflict.clientId}'),
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: colors.onErrorContainer),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                conflict.title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(conflict.reason),
              OverflowBar(
                children: [
                  TextButton(
                    onPressed: onRetry,
                    child: const Text('Try again'),
                  ),
                  TextButton(onPressed: onDismiss, child: const Text('Remove')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// RQF-437: check-ins and check-outs that wait for the signal.
class _OfflineQueueCard extends StatelessWidget {
  const _OfflineQueueCard({required this.items});

  final List<OfflineItem> items;

  static String _label(OfflineItem item) {
    final data = item.decodedPayload;
    return switch (item.requestType) {
      LocalDatabase.requestTypeShelterCheckIn =>
        'Check-in ${data['household_code']}',
      LocalDatabase.requestTypeShelterCheckOut =>
        'Check-out ${data['household_code']}',
      _ => 'Household without QR, ${data['people_count']} people',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('shelter_offline_queue'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_send),
              title: Text('${items.length} waiting to be sent'),
              subtitle: const Text(
                'Saved on this phone. Sent in this order when the signal is '
                'back.',
              ),
            ),
            for (final (index, item) in items.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('${index + 1}. ${_label(item)}'),
              ),
          ],
        ),
      ),
    );
  }
}

/// RQF-437: no counts and no alerts are shown, because they are not known.
class _DetailsMissingCard extends StatelessWidget {
  const _DetailsMissingCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('household_details_missing'),
      child: ListTile(
        leading: const Icon(Icons.help_outline),
        title: Text(code),
        subtitle: const Text(
          'The details of this household are not on this phone. Ask the '
          'family for the number of people and any medical needs.',
        ),
      ),
    );
  }
}
