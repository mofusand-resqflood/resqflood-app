import 'package:flutter/material.dart';

import '../../models/aid_pledge.dart';
import '../../services/session_service.dart';
import 'chat/chat_screen.dart';
import 'checkin/shelter_checkin_sheet.dart';
import 'deliver/deliver_screen.dart';
import 'home/home_screen.dart';
import 'needs/needs_screen.dart';
import 'pledge/new_aid_pledge_sheet.dart';
import 'profile/org_profile_sheet.dart';
import 'stock/stock_screen.dart';

class ShelterShell extends StatefulWidget {
  const ShelterShell({
    super.key,
    this.onSignOut,
    this.unreadChatCount = 0,
  });

  final Future<void> Function()? onSignOut;
  final int unreadChatCount;

  @override
  State<ShelterShell> createState() => _ShelterShellState();
}

class _ShelterShellState extends State<ShelterShell> {
  int _selectedIndex = 0;

  static const int _needsTabIndex = 1;
  static const int _stockTabIndex = 2;
  static const int _checkinTabIndex = 3;
  static const int _deliverTabIndex = 4;

  static const List<String> _tabTitles = [
    'Shelter Home',
    'Needs',
    'Stock',
    'Resident Check-in',
    'Deliver',
    'Chat',
  ];

  void _openNeedsTab() {
    setState(() {
      _selectedIndex = _needsTabIndex;
    });
  }

  void _openStockTab() {
    setState(() {
      _selectedIndex = _stockTabIndex;
    });
  }

  void _openCheckinTab() {
    setState(() {
      _selectedIndex = _checkinTabIndex;
    });
  }

  void _openDeliverTab() {
    setState(() {
      _selectedIndex = _deliverTabIndex;
    });
  }

  Future<void> _logout(BuildContext context) async {
    try {
      await (widget.onSignOut?.call() ?? SessionService.instance.signOut());
    } catch (_) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign out could not finish. Please retry.'),
        ),
      );
    }
  }

  void _openOrgProfile(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OrgProfileSheet(onSignOut: widget.onSignOut),
    );
  }

  Future<void> _openNewPledge() async {
    await NewAidPledgeSheet.show(
      context,
      prefill: AidPledgePrefill.fromPlusButton(),
    );
  }

  List<Widget> get _pages => [
    HomeScreen(
      onOpenLiveTracking: _openDeliverTab,
      onOpenNeedsTab: _openNeedsTab,
      onOpenStockTab: _openStockTab,
      onOpenHouseholds: _openCheckinTab,
      onOpenOccupancy: _openCheckinTab,
    ),
    const NeedsScreen(),
    const StockScreen(),
    const ShelterCheckinSheet(),
    const DeliverScreen(),
    const ChatScreen(),
  ];

  Widget _buildChatIcon({required bool selected}) {
    final icon = Icon(
      selected ? Icons.chat_bubble : Icons.chat_bubble_outline,
    );

    if (widget.unreadChatCount <= 0) {
      return icon;
    }

    return Badge(
      label: Text(
        widget.unreadChatCount > 99
            ? '99+'
            : widget.unreadChatCount.toString(),
      ),
      child: icon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      key: const Key('shelter_shell'),
      appBar: AppBar(
        title: Text(_tabTitles[_selectedIndex]),
        actions: [
          IconButton(
            key: const Key('shelter_profile_button'),
            tooltip: 'Organisation Profile',
            onPressed: () => _openOrgProfile(context),
            icon: const Icon(Icons.account_circle_outlined),
          ),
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
      floatingActionButton: FloatingActionButton(
        key: const Key('shelter_new_pledge_button'),
        tooltip: 'Create new aid pledge',
        onPressed: _openNewPledge,
        child: const Icon(Icons.add),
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
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.volunteer_activism_outlined),
            selectedIcon: Icon(Icons.volunteer_activism),
            label: 'Needs',
          ),
          const NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Stock',
          ),
          const NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: Icon(Icons.qr_code_scanner),
            label: 'Check-in',
          ),
          const NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Deliver',
          ),
          NavigationDestination(
            icon: _buildChatIcon(selected: false),
            selectedIcon: _buildChatIcon(selected: true),
            label: 'Chat',
          ),
        ],
      ),
    );
  }
}