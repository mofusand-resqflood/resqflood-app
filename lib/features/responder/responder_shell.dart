import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/session_service.dart';
import 'auth/biometric_unlock_screen.dart';
import 'home/widgets/live_alerts_feed.dart';
import 'shell/panic_button.dart';
import 'shell/profile_sheet.dart';
import 'requests/requests_screen.dart';
import 'home/command_center_screen.dart';

class ResponderShell extends StatefulWidget {
  const ResponderShell({super.key, this.onSignOut});

  final Future<void> Function()? onSignOut;

  @override
  State<ResponderShell> createState() => _ResponderShellState();
}

class _ResponderShellState extends State<ResponderShell> {
  int _selectedIndex = 0;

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
        onSignOut: widget.onSignOut,
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    try {
      await (widget.onSignOut?.call() ?? SessionService.instance.signOut());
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

  // The 5 tabs for the Responder Shell
  List<Widget> get _pages => [
    const RequestsScreen(), // Tab 0: Priority Queue
    const CommandCenterScreen(), // Tab 1: Command Center
    const Center(child: Text('Active Missions')), // Tab 2
    const Center(child: Text('Team Roster')), // Tab 3
    const Center(child: Text('Reports')), // Tab 4
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      key: const Key('responder_shell'),
      appBar: AppBar(
        title: Text(_selectedIndex == 0 ? 'Priority Queue' : 'Responder Command'),
        actions: [
          // RQF-361: press and hold 2 s to send a panic alert.
          const PanicButton(),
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
      body: Column(
        children: [
          // RQF-361: station panic alerts (Realtime), hidden when none.
          const LiveAlertsFeed(),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: _pages,
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: colors.surfaceContainerHighest,
        indicatorColor: colors.secondaryContainer,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_run_outlined),
            selectedIcon: Icon(Icons.directions_run),
            label: 'Missions',
          ),
          NavigationDestination(
            icon: Icon(Icons.group_outlined),
            selectedIcon: Icon(Icons.group),
            label: 'Teams',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Reports',
          ),
        ],
      ),
    );
  }
}
