import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/session_service.dart';
import 'auth/biometric_unlock_screen.dart';
import 'shell/profile_sheet.dart';
import 'requests/requests_screen.dart';

class ResponderShell extends StatelessWidget {
  const ResponderShell({super.key, this.onSignOut});

  final Future<void> Function()? onSignOut;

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
        onSignOut: onSignOut,
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    try {
      await (onSignOut?.call() ?? SessionService.instance.signOut());
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sign out could not finish. Please retry.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('responder_shell'),
    appBar: AppBar(
      title: const Text('Responder Command'),
      actions: [
        IconButton(
          tooltip: 'Lock screen',
          icon: const Icon(Icons.lock_outline),
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const BiometricUnlockScreen(),
              ),
            );
          },
        ),
        IconButton(
          tooltip: 'Responder Profile',
          icon: const Icon(Icons.account_circle_outlined),
          onPressed: () => _openProfileSheet(context),
        ),
        IconButton(
          key: const Key('responder_logout_button'),
          tooltip: 'Sign Out',
          icon: const Icon(Icons.logout),
          onPressed: () => _logout(context),
        ),
      ],
    ),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'First Responder Command Center\n'
          'Tap the profile icon in the top-right to enable Biometric Unlock.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
