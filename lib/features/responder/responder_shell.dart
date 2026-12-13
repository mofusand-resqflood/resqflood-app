import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/session_service.dart';
import 'auth/biometric_unlock_screen.dart';
import 'home/widgets/live_alerts_feed.dart';
import 'shell/global_header.dart';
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

  // Keep all five responder destinations mounted.
  List<Widget> get _pages => [
    const RequestsScreen(),
    const CommandCenterScreen(),
    const Center(child: Text('Active Missions')),
    const Center(child: Text('Team Roster')),
    const Center(child: Text('Reports')),
  ];

  static const List<String> _tabTitles = [
    'Priority Queue',
    'Responder Command',
    'Active Missions',
    'Team Roster',
    'Reports',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      key: const Key('responder_shell'),
      appBar: GlobalHeader(
        title: _tabTitles[_selectedIndex],
        panicButton: const PanicButton(),
        onProfilePressed: () => _openProfileSheet(context),
        additionalActions: [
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
            key: const Key('responder_logout_button'),
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout),
            onPressed: () => _logout(context),
          ),
        ],
      ),
      body: Column(
        children: [
          const LiveAlertsFeed(),
          Expanded(
            child: IndexedStack(index: _selectedIndex, children: _pages),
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
