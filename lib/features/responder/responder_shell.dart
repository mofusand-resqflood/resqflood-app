// ResQFlood | First Responder | Responder Shell
//
// RQF-358: five persistent tabs: Home, Requests, Maps, Teams and Reports.
// Home shows the current mission and dispatch card; Maps shows the map.
//
// The global header (RQF-359) and live alerts feed stay visible while
// navigating. IndexedStack keeps each tab mounted so its state is retained.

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
import 'teams/teams_screen.dart';
import 'home/widgets/mini_operational_map.dart';
import 'maps/tactical_map_screen.dart';

class ResponderShell extends StatefulWidget {
  const ResponderShell({
    super.key,
    this.onSignOut,
    this.homePage,
    this.requestsPage,
    this.mapsPage,
    this.liveAlertsFeed,
    this.panicButton,
    this.networkIndicator,
  });

  final Future<void> Function()? onSignOut;

  // Optional widget overrides, used by isolated widget tests.
  final Widget? homePage;
  final Widget? requestsPage;
  final Widget? mapsPage;
  final Widget? liveAlertsFeed;
  final Widget? panicButton;
  final Widget? networkIndicator;

  @override
  State<ResponderShell> createState() => _ResponderShellState();
}

class _ResponderShellState extends State<ResponderShell> {
  int _selectedIndex = 0;
  bool _signingOut = false;

  static const _tabTitles = [
    'Priority Queue',
    'Responder Command',
    'Active Missions',
    'Teams',
    'Reports',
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

    if (confirmed != true || !context.mounted) return;

    setState(() => _signingOut = true);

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
    } finally {
      if (mounted) {
        setState(() => _signingOut = false);
      }
    }
  }

  // Keep all five responder destinations mounted.
  List<Widget> get _pages => [
        const RequestsScreen(),
        const CommandCenterScreen(),
        const Center(child: Text('Active Missions')),
        const TeamsScreen(),
        const Center(child: Text('Reports')),
      ];
  // All five responder destinations stay mounted in the IndexedStack.
  late final List<Widget> _pages = [
    widget.homePage ??
        const CommandCenterScreen(showAppBar: false, showMiniMap: false),
    widget.requestsPage ?? const RequestsScreen(),
    widget.mapsPage ?? const TacticalMapScreen(),
    const _ResponderPlaceholderScreen(
      title: 'Teams',
      subtitle: 'Team information and coordination will appear here.',
      icon: Icons.groups_outlined,
    ),
    const _ResponderPlaceholderScreen(
      title: 'Reports',
      subtitle: 'Responder reports and activity summaries will appear here.',
      icon: Icons.bar_chart_outlined,
    ),
  ];

  static const List<String> _tabTitles = [
    'Home',
    'Requests',
    'Maps',
    'Teams',
    'Reports',
  ];

  void _selectTab(int index) {
    if (index < 0 || index >= _pages.length) return;
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      key: const Key('responder_shell'),
      appBar: GlobalHeader(
        title: _tabTitles[_selectedIndex],
        panicButton: widget.panicButton ?? const PanicButton(),
        networkIndicator: widget.networkIndicator,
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
            onPressed: _signingOut ? null : () => _logout(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // RQF-366: tapping a resident update opens the Requests tab.
          widget.liveAlertsFeed ??
              LiveAlertsFeed(onOpenCase: (_) => _selectTab(1)),
          Expanded(
            child: IndexedStack(index: _selectedIndex, children: _pages),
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
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Maps',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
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

class _ResponderPlaceholderScreen extends StatelessWidget {
  const _ResponderPlaceholderScreen({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ResponderMapsScreen extends StatelessWidget {
  const _ResponderMapsScreen();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [MiniOperationalMap(data: MiniOperationalMapData.sample())],
    );
  }
}