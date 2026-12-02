// ResQFlood | First Responder | Header: Header and 5-tab bottom navigation
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/biometric_unlock_screen.dart';
import 'shell/profile_sheet.dart';
import 'requests/requests_screen.dart';

class ResponderShell extends StatelessWidget {
  const ResponderShell({super.key});

  void _openProfileSheet(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final meta = user?.appMetadata ?? const <String, dynamic>{};
    final userMeta = user?.userMetadata ?? const <String, dynamic>{};

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ProfileSheet(
        stationId: meta['station_id'] as String?,
        memberId: meta['member_id'] as String?,
        fullName: userMeta['full_name'] as String?,
      ),
    );
  }

  void _lockWithBiometrics(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BiometricUnlockScreen(
          onUnlocked: (_) => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Responder Command'),
        actions: [
          IconButton(
            tooltip: 'Lock screen',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => _lockWithBiometrics(context),
          ),
          IconButton(
            tooltip: 'Responder Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => _openProfileSheet(context),
          ),
        ],
      ),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'First Responder Command Center\nTap the profile icon in the top-right to enable Biometric Unlock.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
