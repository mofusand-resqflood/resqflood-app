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

  final List<Widget?> _pages = [
    const RequestsScreen(),
    null,
    null,
    null,
    null,
  ];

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

  Widget _pageForIndex(int index) {
    switch (index) {
      case 0:
        return const RequestsScreen();
      case 1:
        return const CommandCenterScreen();
      case 2:
        return const Center(child: Text('Active Missions'));
      case 3:
        return const Center(child: Text('Team Roster'));
      case 4:
        return const Center(child: Text('Reports'));
      default:
        return const SizedBox.shrink();
    }
  }

  void _selectTab(int index) {
    setState(() {
      _selectedIndex = index;
      _pages[index] ??= _pageForIndex(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      key: const Key('responder_shell'),
      appBar: AppBar(
        title: Text(
          _selectedIndex == 0 ? 'Priority Queue' : 'Responder Command',
        ),
        actions: [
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
          const LiveAlertsFeed(),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: List.generate(
                _pages.length,
                (index) => _pages[index] ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: colors.surfaceContainerHighest,
        indicatorColor: colors.secondaryContainer,
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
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