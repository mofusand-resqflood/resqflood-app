import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'profile/profile_screen.dart';
import 'chatbot/chatbot_tab.dart';
import '../../services/offline_queue_service.dart';
import 'dashboard/dashboard_screen.dart';
import 'nearby/nearby_screen.dart';
import 'sos/sos_form_screen.dart';

class ResidentShell extends StatefulWidget {
  const ResidentShell({super.key});

  @override
  State<ResidentShell> createState() => _ResidentShellState();
}

class _ResidentShellState extends State<ResidentShell> {
  int _selectedIndex = 0;
  int _queueCount = 0;

  late final StreamSubscription<int> _queueCountSubscription;

  @override
  void initState() {
    super.initState();

    final queueService = OfflineQueueService.instance;

    _queueCountSubscription = queueService.queueCountStream.listen((count) {
      if (mounted) {
        setState(() {
          _queueCount = count;
        });
      }
    });

    unawaited(queueService.refreshQueueCount());
    unawaited(_recoverLostSosPhoto());
  }

  Future<void> _recoverLostSosPhoto() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final response = await ImagePicker().retrieveLostData();
      if (response.isEmpty || response.file == null || !mounted) return;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SosFormScreen(recoveredFile: response.file),
          ),
        );
      });
    } catch (e) {
      debugPrint('ResidentShell retrieveLostData error: $e');
    }
  }

  @override
  void dispose() {
    unawaited(_queueCountSubscription.cancel());

    super.dispose();
  }

  List<Widget> get _pages => [
    DashboardScreen(
      onOpenNearby: () => setState(() => _selectedIndex = 1),
      onOpenAsk: () => setState(() => _selectedIndex = 2),
    ),
    const NearbyScreen(),
    const ChatbotTab(),
    _SyncTab(queueCount: _queueCount),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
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
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.location_on_outlined),
            selectedIcon: Icon(Icons.location_on),
            label: 'Nearby',
          ),
          const NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Ask',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _queueCount > 0,
              label: Text('$_queueCount'),
              child: const Icon(Icons.sync_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: _queueCount > 0,
              label: Text('$_queueCount'),
              child: const Icon(Icons.sync),
            ),
            label: 'Sync',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _SyncTab extends StatelessWidget {
  const _SyncTab({required this.queueCount});

  final int queueCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.sync, size: 64, color: colors.primary),
          const SizedBox(height: 16),
          Text('Sync Tab', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    queueCount == 0
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_upload_outlined,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    queueCount == 0
                        ? 'All data synced'
                        : '$queueCount item(s) waiting to sync',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
