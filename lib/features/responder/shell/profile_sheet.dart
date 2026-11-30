// ResQFlood | First Responder | Header: Profile, duty toggle, biometric switch, sign out
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/auth_role_cache.dart';
import '../../../services/biometric_service.dart';
import '../../../services/location_broadcast_service.dart';

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    this.broadcastService,
    this.biometricService,
    this.stationId,
    this.memberId,
    this.fullName,
    this.onSignedOut,
  });

  final LocationBroadcastService? broadcastService;
  final BiometricService? biometricService;
  final String? stationId;
  final String? memberId;
  final String? fullName;
  final VoidCallback? onSignedOut;

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  late final BiometricService _biometricService;

  bool _isLoading = true;
  bool _isSupported = false;
  bool _biometricEnabled = false;
  bool _isUpdatingBiometric = false;
  late bool _onDuty;

  @override
  void initState() {
    super.initState();
    _biometricService = widget.biometricService ?? BiometricService();
    _onDuty = widget.broadcastService?.isOnDuty ?? true;
    _loadBiometricState();
  }

  Future<void> _loadBiometricState() async {
    final supported = await _biometricService.isDeviceSupported();
    final enabled = supported
        ? await _biometricService.isBiometricEnabled()
        : false;

    if (!mounted) return;
    setState(() {
      _isSupported = supported;
      _biometricEnabled = enabled;
      _isLoading = false;
    });
  }

  Future<void> _toggleDuty(bool value) async {
    setState(() => _onDuty = value);
    await widget.broadcastService?.setOnDuty(value);
  }

  Future<void> _toggleBiometric(bool nextValue) async {
    if (_isUpdatingBiometric) return;

    setState(() => _isUpdatingBiometric = true);

    final updatedState = await _biometricService.setBiometricEnabled(
      nextValue,
      stationId: widget.stationId,
      memberId: widget.memberId,
      fullName: widget.fullName,
    );

    if (!mounted) return;
    setState(() {
      _biometricEnabled = updatedState;
      _isUpdatingBiometric = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          updatedState
              ? 'Biometric unlock enabled for future sign-ins.'
              : nextValue
              ? 'Could not verify biometrics. Biometric unlock remains off.'
              : 'Biometric unlock turned off.',
        ),
      ),
    );
  }

  Future<void> _handleSignOut() async {
    widget.broadcastService?.stopBroadcasting();
    await _biometricService.clearBiometricData();

    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      if (userId != null) {
        await AuthRoleCache.clear(userId);
      }
      await client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // Allow callback/navigation even if Supabase is not initialized in tests.
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onSignedOut?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final displayName = widget.fullName?.isNotEmpty == true
        ? widget.fullName!
        : 'First Responder';
    final station = widget.stationId ?? 'RESQ-STATION';
    final member = widget.memberId ?? 'RESPONDER';
    final isOnDuty = widget.broadcastService?.isOnDuty ?? _onDuty;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: colors.primaryContainer,
                  child: Icon(
                    Icons.local_fire_department,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Station $station  •  ID $member',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            SwitchListTile.adaptive(
              key: const Key('responder_duty_switch'),
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                isOnDuty ? Icons.radio_button_checked : Icons.bedtime_outlined,
                color: isOnDuty ? colors.primary : colors.onSurfaceVariant,
              ),
              title: const Text('On Active Duty'),
              subtitle: Text(
                isOnDuty
                    ? 'Receiving alerts & broadcasting live GPS on missions'
                    : 'Off shift — alerts & live GPS broadcasting paused',
              ),
              value: isOnDuty,
              onChanged: _toggleDuty,
            ),
            SwitchListTile.adaptive(
              key: const Key('biometric_unlock_switch'),
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.fingerprint,
                color: _biometricEnabled
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
              title: const Text('Biometric Unlock'),
              subtitle: Text(
                _isLoading
                    ? 'Checking biometric hardware...'
                    : _isSupported
                    ? 'Unlock saved session with fingerprint or face recognition'
                    : 'Biometric authentication is not set up on this device',
              ),
              value: _biometricEnabled,
              onChanged: (_isLoading || !_isSupported || _isUpdatingBiometric)
                  ? null
                  : _toggleBiometric,
            ),
            const Divider(),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _handleSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}
