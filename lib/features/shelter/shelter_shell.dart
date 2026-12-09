import 'package:flutter/material.dart';

import '../../services/session_service.dart';
import 'stock/stock_screen.dart';

/// Authenticated shelter entry shell, not the later dashboard feature.
class ShelterShell extends StatefulWidget {
  const ShelterShell({super.key, this.onSignOut});

  final Future<void> Function()? onSignOut;

  @override
  State<ShelterShell> createState() => _ShelterShellState();
}

class _ShelterShellState extends State<ShelterShell> {
  int _selectedIndex = 0;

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

  // Define the tabs for the Shelter Manager app
  List<Widget> get _pages => [
    const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Your shelter manager access is verified.\n'
              'Dashboard features are coming soon.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
    const StockScreen(), // Tab 1: Inventory Screen
    const Center(child: Text('Chat Channels Placeholder')),
    const Center(child: Text('Profile Placeholder')),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      key: const Key('shelter_shell'),
      appBar: AppBar(
        title: Text(_selectedIndex == 1 ? 'Depot Inventory' : 'Shelter Manager'),
        actions: [
          IconButton(
            key: const Key('shelter_logout_button'),
            tooltip: 'Log Out',
            onPressed: () => _logout(context),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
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
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Inventory',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}