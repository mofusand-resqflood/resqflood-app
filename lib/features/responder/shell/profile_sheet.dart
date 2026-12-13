import 'package:flutter/material.dart';

import '../../../services/biometric_service.dart';
import '../../../services/location_broadcast_service.dart';
import '../../../services/session_service.dart';

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    this.broadcastService,
    this.biometricService,
    this.stationId,
    this.memberId,
    this.fullName,
    this.onSignedOut,
    this.onSignOut,
  });

  final LocationBroadcastService? broadcastService;
  final BiometricService? biometricService;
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

  bool _loading = true;
  bool _supported = false;
  bool _enabled = false;
  bool _updating = false;
  bool _signingOut = false;
  late bool _onDuty = widget.broadcastService?.isOnDuty ?? true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final supported = await _biometric.isDeviceSupported();
    final enabled = supported && await _biometric.isBiometricEnabled();

    if (mounted) {
      setState(() {
        _supported = supported;
        _enabled = enabled;
        _loading = false;
      });
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    if (_updating || _signingOut) return;
    setState(() => _updating = true);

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
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    widget.broadcastService?.stopBroadcasting();

    try {
      await (widget.onSignOut?.call() ??
          SessionService.instance.signOut());

      if (!mounted) return;
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      widget.onSignedOut?.call();
    } catch (_) {
      _message('Sign out could not finish. Please retry.');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final duty = widget.broadcastService?.isOnDuty ?? _onDuty;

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
              '  •  ID ${widget.memberId ?? 'RESPONDER'}',
            ),
            const Divider(),
            SwitchListTile.adaptive(
              key: const Key('responder_duty_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('On Active Duty'),
              subtitle: Text(
                duty
                    ? 'Receiving alerts & broadcasting live GPS on missions'
                    : 'Off shift — alerts & live GPS broadcasting paused',
              ),
              value: duty,
              onChanged: _signingOut
                  ? null
                  : (value) async {
                      setState(() => _onDuty = value);
                      await widget.broadcastService?.setOnDuty(value);
                    },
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
                  _loading || !_supported || _updating || _signingOut
                      ? null
                      : _toggleBiometric,
            ),
            const Divider(),
            OutlinedButton.icon(
              onPressed: _signingOut ? null : _signOut,
              icon: const Icon(Icons.logout),
              label: Text(_signingOut ? 'Signing out…' : 'Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}
