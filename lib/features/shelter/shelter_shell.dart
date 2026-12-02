import 'package:flutter/material.dart';

import '../../services/session_service.dart';

/// Authenticated shelter entry shell, not the later dashboard feature.
class ShelterShell extends StatelessWidget {
  const ShelterShell({super.key, this.onSignOut});

  final Future<void> Function()? onSignOut;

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
    key: const Key('shelter_shell'),
    appBar: AppBar(
      title: const Text('Shelter Manager'),
      actions: [
        IconButton(
          key: const Key('shelter_logout_button'),
          tooltip: 'Log Out',
          onPressed: () => _logout(context),
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Your shelter manager access is verified.\n'
          'The shelter dashboard will be added in its own feature work.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
