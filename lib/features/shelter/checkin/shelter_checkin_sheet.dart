import 'package:flutter/material.dart';

import '../../../services/household_service.dart';
import 'widgets/household_result_card.dart';
import 'widgets/qr_scanner_view.dart';

class ShelterCheckinSheet extends StatefulWidget {
  const ShelterCheckinSheet({
    super.key,
    HouseholdService? householdService,
  }) : _householdService = householdService;

  final HouseholdService? _householdService;

  @override
  State<ShelterCheckinSheet> createState() => _ShelterCheckinSheetState();
}

class _ShelterCheckinSheetState extends State<ShelterCheckinSheet> {
  late final HouseholdService _service;
  Map<String, dynamic>? _resident;
  String? _token;
  String? _message;
  bool _loading = false;
  bool _completed = false;
  int _pendingCount = 0;
  List<Map<String, dynamic>> _pendingScans = [];

  @override
  void initState() {
    super.initState();
    _service = widget._householdService ?? HouseholdService();
    _refreshPendingCount();
  }

  Future<void> _refreshPendingCount() async {
    try {
      final pending = await _service.getPendingScans();
      if (mounted) {
        setState(() {
          _pendingScans = pending;
          _pendingCount = pending.length;
        });
      }
    } catch (_) {
      // Pending scans are unavailable until the service is initialized.
      if (mounted) setState(() => _pendingCount = 0);
    }
  }

  Future<void> _onScanned(String token) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _resident = null;
      _token = token;
      _message = 'Verifying resident pass with the server...';
      _completed = false;
    });

    try {
      final resident = await _service.previewResidentPass(token);

      if (!mounted) return;
      setState(() {
        _resident = resident;
        _message = resident['already_checked_in'] == true
            ? 'Resident already has an active check-in.'
            : 'Resident verified. Review the details before confirming.';
      });
    } catch (error) {
      final networkFailure = _isLikelyNetworkError(error);

      if (networkFailure) {
        try {
          await _service.savePendingScan(token);
          await _refreshPendingCount();
        } catch (_) {
          // The scan remains unverified and is not treated as a check-in.
        }
      }

      if (!mounted) return;
      setState(() {
        _message = networkFailure
            ? 'Network unavailable. Scan saved for later verification. '
                'The resident has NOT been checked in.'
            : 'Pass verification failed: $error';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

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

  Future<void> _retryPendingScan(String token) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _message = 'Retrying pending scan verification...';
      _resident = null;
      _token = token;
    });

    try {
      final resident = await _service.previewResidentPass(token);

      if (!mounted) return;

      if (resident['already_checked_in'] == true) {
        await _service.removePendingScan(token);
        await _refreshPendingCount();
      }

      setState(() {
        _resident = resident;
        _message = resident['already_checked_in'] == true
            ? 'This resident already has an active check-in.'
            : 'Pass verified. Review the details and confirm check-in.';
      });
    } catch (error) {
      if (!mounted) return;

      if (!_isLikelyNetworkError(error)) {
        await _service.removePendingScan(token);
        await _refreshPendingCount();
      }

      setState(() {
        _message = _isLikelyNetworkError(error)
            ? 'Still offline. This scan remains pending.'
            : 'Pending pass rejected and removed: $error';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
  Future<void> _confirmCheckin() async {
    final token = _token;
    if (token == null || _resident == null || _loading) return;
    if (_resident!['already_checked_in'] == true) return;

    setState(() {
      _loading = true;
      _message = 'Creating shelter check-in...';
    });

    try {
      final result = await _service.confirmResidentCheckin(token);

      if (result['success'] != true) {
        throw Exception('The server did not confirm the check-in.');
      }

      await _service.removePendingScan(token);
      await _refreshPendingCount();

      if (!mounted) return;
      setState(() {
        _completed = true;
        _resident = null;
        _message =
            'Check-in completed successfully. '
            'Household ID: ${result['household_id']}';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = 'Check-in was not completed: $error';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _scanAnother() {
    setState(() {
      _resident = null;
      _token = null;
      _message = null;
      _completed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shelter Resident Check-in'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Badge(
                isLabelVisible: _pendingCount > 0,
                label: Text('$_pendingCount'),
                child: const Icon(Icons.cloud_upload_outlined),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_pendingCount > 0)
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
                        title: Text('$_pendingCount pending scan(s)'),
                        subtitle: const Text(
                          'Not verified or checked in. Retry when online.',
                        ),
                      ),
                      ..._pendingScans.map((scan) {
                        final token = scan['token'] as String?;
                        return ListTile(
                          dense: true,
                          title: Text(
                            token == null
                                ? 'Invalid saved scan'
                                : 'Pending resident pass',
                          ),
                          trailing: TextButton(
                            onPressed: _loading || token == null
                                ? null
                                : () => _retryPendingScan(token),
                            child: const Text('Retry'),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            if (_resident == null && !_completed) ...[
              const Text(
                'Scan resident personal QR pass',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              QrScannerView(
                onScanned: _onScanned,
                enabled: !_loading,
              ),
            ],
            if (_loading) ...[
              const SizedBox(height: 20),
              const Center(child: CircularProgressIndicator()),
            ],
            if (_resident != null) ...[
              const SizedBox(height: 20),
              HouseholdResultCard(resident: _resident!),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loading ||
                        _resident!['already_checked_in'] == true
                    ? null
                    : _confirmCheckin,
                icon: const Icon(Icons.how_to_reg),
                label: const Text('Confirm and check in resident'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _loading ? null : _scanAnother,
                child: const Text('Cancel and scan another'),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: _completed ? Colors.green : null,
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
                label: const Text('Scan next resident'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
 