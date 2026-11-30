// ResQFlood | First Responder | Header: Profile, duty toggle, sign out
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/location_broadcast_service.dart';

class ProfileSheet extends StatelessWidget {
  const ProfileSheet({
    super.key,
    required this.broadcastService,
    this.stationId,
    this.memberId,
    this.fullName,
  });

  final LocationBroadcastService broadcastService;
  final String? stationId;
  final String? memberId;
  final String? fullName;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: broadcastService,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                fullName?.isNotEmpty == true ? fullName! : 'First Responder',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if ((stationId ?? '').isNotEmpty || (memberId ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Station ${stationId ?? '-'} • ID ${memberId ?? '-'}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              const SizedBox(height: 16),
              SwitchListTile(
                key: const Key('responder_duty_switch'),
                contentPadding: EdgeInsets.zero,
                secondary: Icon(
                  broadcastService.isOnDuty
                      ? Icons.verified_user_outlined
                      : Icons.pause_circle_outline,
                ),
                title: const Text('On Duty'),
                subtitle: Text(
                  broadcastService.isOnDuty
                      ? 'Active — live GPS broadcasts during missions'
                      : 'Off Duty — live GPS broadcasting stopped',
                ),
                value: broadcastService.isOnDuty,
                onChanged: (nextValue) => broadcastService.setOnDuty(nextValue),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  broadcastService.stopBroadcasting();
                  await Supabase.instance.client.auth.signOut(
                    scope: SignOutScope.local,
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
            ],
          ),
        );
      },
    );
  }
}
