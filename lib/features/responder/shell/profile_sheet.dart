import 'package:flutter/material.dart';

import '../../../services/biometric_service.dart';
import '../../../services/duty_status_service.dart';
import '../../../services/location_broadcast_service.dart';
import '../../../services/session_service.dart';

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    this.broadcastService,
    this.biometricService,
    this.dutyStatusService,
    this.stationId,
    this.memberId,
    this.fullName,
    this.onSignedOut,
    this.onSignOut,
  });

  final LocationBroadcastService? broadcastService;
  final BiometricService? biometricService;
  final DutyStatusService? dutyStatusService;
  final String? stationId;
  final String? memberId;
  final String? fullName;
  final VoidCallback? onSignedOut;
  final Future<void> Function()? onSignOut;

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  late final BiometricService _biometric =
      widget.biometricService ?? BiometricService();

  late final DutyStatusService _dutyService =
      widget.dutyStatusService ?? DutyStatusService();

  bool _loading = true;
  bool _supported = false;
  bool _enabled = false;
  bool _biometricUpdating = false;
  bool _dutyLoading = true;
  bool _dutyUpdating = false;
  bool _signingOut = false;

  bool? _onDuty;
  String? _dutyError;

  @override
  void initState() {
    super.initState();

    // Load these independently. Biometric initialization must not
    // block the responder duty-status request.
    _loadDutyStatus();
    _loadBiometrics();
  }

  Future<void> _loadDutyStatus() async {
    try {
      final duty = await _dutyService.getMyDutyStatus();

      if (!mounted) return;

      setState(() {
        _onDuty = duty;
        _dutyError = null;
        _dutyLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _onDuty = null;
        _dutyError = 'Could not load your saved duty status. Please retry.';
        _dutyLoading = false;
      });
    }
  }

  Future<void> _loadBiometrics() async {
    try {
      final supported = await _biometric.isDeviceSupported();
      final enabled = supported && await _biometric.isBiometricEnabled();

      if (!mounted) return;

      setState(() {
        _supported = supported;
        _enabled = enabled;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _supported = false;
        _enabled = false;
        _loading = false;
      });
    }
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleDuty(bool value) async {
    if (_dutyUpdating || _signingOut || _onDuty == null) return;

    setState(() => _dutyUpdating = true);

    try {
      final savedStatus = await _dutyService.setMyDutyStatus(value);

      if (!mounted) return;

      setState(() {
        _onDuty = savedStatus;
        _dutyError = null;
      });

      await widget.broadcastService?.setOnDuty(savedStatus);

      _message(
        savedStatus
            ? 'Your status is now On Duty.'
            : 'Your status is now Off Duty.',
      );
    } catch (_) {
      _message('Duty status could not be saved. Please retry.');
    } finally {
      if (mounted) {
        setState(() => _dutyUpdating = false);
      }
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    if (_biometricUpdating || _signingOut) return;

    setState(() => _biometricUpdating = true);

    try {
      final enabled = await _biometric.setBiometricEnabled(
        value,
        stationId: widget.stationId,
        memberId: widget.memberId,
        fullName: widget.fullName,
      );

      if (!mounted) return;

      setState(() => _enabled = enabled);

      _message(
        enabled
            ? 'Biometric unlock enabled for future sign-ins.'
            : value
            ? 'Could not verify biometrics. Biometric unlock remains off.'
            : 'Biometric unlock turned off.',
      );
    } catch (_) {
      _message('Biometric settings could not be saved. Please retry.');
    } finally {
      if (mounted) {
        setState(() => _biometricUpdating = false);
      }
    }
  }

  Future<void> _confirmSignOut() async {
    if (_signingOut) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Are you sure you want to sign out of your responder account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _signOut();
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;

    setState(() => _signingOut = true);

    try {
      widget.broadcastService?.stopBroadcasting();

      await (widget.onSignOut?.call() ?? SessionService.instance.signOut());

      if (!mounted) return;

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      widget.onSignedOut?.call();
    } catch (_) {
      _message('Sign out could not finish. Please retry.');
    } finally {
      if (mounted) {
        setState(() => _signingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final duty = _onDuty ?? false;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.fullName?.isNotEmpty == true
                  ? widget.fullName!
                  : 'First Responder',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              'Station ${widget.stationId ?? 'RESQ-STATION'}'
              '  â€¢  ID ${widget.memberId ?? 'RESPONDER'}',
            ),
            const Divider(),
            SwitchListTile.adaptive(
              key: const Key('responder_duty_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('On Active Duty'),
              subtitle: Text(
                _dutyLoading
                    ? 'Loading saved duty status...'
                    : _dutyError ??
                          (duty
                              ? 'Receiving alerts & broadcasting live GPS on missions'
                              : 'Off shift â€” alerts & live GPS broadcasting paused'),
              ),
              value: duty,
              onChanged:
                  _dutyLoading ||
                      _dutyUpdating ||
                      _signingOut ||
                      _onDuty == null
                  ? null
                  : _toggleDuty,
            ),
            if (_dutyError != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _dutyLoading || _dutyUpdating
                      ? null
                      : () async {
                          setState(() {
                            _dutyLoading = true;
                            _dutyError = null;
                          });

                          try {
                            final status = await _dutyService.getMyDutyStatus();

                            if (!mounted) return;

                            setState(() {
                              _onDuty = status;
                              _dutyError = null;
                              _dutyLoading = false;
                            });
                          } catch (_) {
                            if (!mounted) return;

                            setState(() {
                              _onDuty = null;
                              _dutyError = 'Could not load your saved duty status. Please retry.';
                              _dutyLoading = false;
                            });
                          }
                        },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ),
            SwitchListTile.adaptive(
              key: const Key('biometric_unlock_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Biometric Unlock'),
              subtitle: Text(
                _loading
                    ? 'Checking biometric hardware...'
                    : _supported
                    ? 'Unlock saved session with fingerprint or face recognition'
                    : 'Biometric authentication is not set up on this device',
              ),
              value: _enabled,
              onChanged:
                  _loading || !_supported || _biometricUpdating || _signingOut
                  ? null
                  : _toggleBiometric,
            ),
            const Divider(),
            OutlinedButton.icon(
              onPressed: _signingOut ? null : _confirmSignOut,
              icon: const Icon(Icons.logout),
              label: Text(_signingOut ? 'Signing outâ€¦' : 'Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}
