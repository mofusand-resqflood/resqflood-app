// ResQFlood | Shelter Manager | Check-in: Scan and check in (RQF-430)
// RQF-431: check in, check out, live occupancy and flag need.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/household.dart';
import '../../../models/shelter.dart';
import '../../../services/household_service.dart';
import '../../../services/occupancy_service.dart';
import 'widgets/checkin_actions_bar.dart';
import 'widgets/flag_need_sheet.dart';
import 'widgets/household_result_card.dart';
import 'widgets/qr_scanner_view.dart';

class ShelterCheckinSheet extends StatefulWidget {
  const ShelterCheckinSheet({
    super.key,
    HouseholdService? householdService,
    this.occupancyService,
  }) : _householdService = householdService;

  final HouseholdService? _householdService;

  /// Tests pass a fake service. The app uses the real one.
  final OccupancyService? occupancyService;

  @override
  State<ShelterCheckinSheet> createState() => _ShelterCheckinSheetState();
}

class _ShelterCheckinSheetState extends State<ShelterCheckinSheet> {
  late final HouseholdService _service;
  late final OccupancyService _occupancy;
  StreamSubscription<Shelter?>? _shelterSubscription;
  Shelter? _shelter;
  Household? _household;
  String? _message;
  bool _loading = false;
  bool _completed = false;
  List<String> _pendingScans = [];

  @override
  void initState() {
    super.initState();
    _service = widget._householdService ?? HouseholdService();
    _occupancy = widget.occupancyService ?? OccupancyService();
    _refreshPendingCount();
    _shelterSubscription = _occupancy.watchMyShelter().listen(
      (shelter) {
        if (mounted) setState(() => _shelter = shelter);
      },
      // An old count could be wrong, so none is shown until it is live again.
      onError: (_) {
        if (mounted) setState(() => _shelter = null);
      },
    );
  }

  @override
  void dispose() {
    _shelterSubscription?.cancel();
    super.dispose();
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

  Future<void> _onScanned(String code) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _household = null;
      _message = 'Looking up household $code...';
      _completed = false;
    });

    try {
      final household = await _service.findByCode(code);

      if (!mounted) return;
      setState(() {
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

      if (!mounted) return;
      setState(() {
        _message = networkFailure
            ? 'Network unavailable. Scan saved for later verification. '
                  'The household has NOT been checked in.'
            : 'Household lookup failed: ${_errorText(error)}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _errorText(Object error) =>
      error is PostgrestException ? error.message : '$error';

  bool _isLikelyNetworkError(Object error) {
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
      final household = await _service.findByCode(code);

      if (!mounted) return;

      if (household.alreadyCheckedIn) {
        await _service.removePendingScan(code);
        await _refreshPendingCount();
      }

      if (!mounted) return;
      setState(() {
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
      final change = checkIn
          ? await _occupancy.checkIn(code)
          : await _occupancy.checkOut(code);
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
            if (household == null && !_completed) ...[
              const Text(
                'Scan household QR pass',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              QrScannerView(onScanned: _onScanned, enabled: !_loading),
            ],
            if (_loading) ...[
              const SizedBox(height: 20),
              const Center(child: CircularProgressIndicator()),
            ],
            if (household != null) ...[
              const SizedBox(height: 20),
              HouseholdResultCard(household: household),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _loading ? null : _scanAnother,
                child: const Text('Cancel and scan another'),
              ),
            ],
            const SizedBox(height: 16),
            CheckinActionsBar(
              shelter: _shelter,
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
                    style: TextStyle(color: _completed ? Colors.green : null),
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
