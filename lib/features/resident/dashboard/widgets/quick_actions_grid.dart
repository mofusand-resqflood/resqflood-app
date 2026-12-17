import 'package:flutter/material.dart';

import '../../../../core/app_routes.dart';

class QuickActionsGrid extends StatelessWidget {
  const QuickActionsGrid({super.key, this.onOpenNearby, this.onOpenAsk});

  /// Switch the resident shell to the Nearby tab. When null, the tile opens
  /// the named route instead.
  final VoidCallback? onOpenNearby;

  /// Switch the resident shell to the Ask tab. When null, the tile opens the
  /// named route instead.
  final VoidCallback? onOpenAsk;

  List<_QuickAction> get _actions => [
    // The flood depth photo is taken inside the SOS form (RQF-312).
    const _QuickAction(
      title: 'Photo depth',
      subtitle: 'Report flood depth',
      icon: Icons.water,
      color: Colors.blue,
      route: AppRoutes.sosForm,
    ),
    _QuickAction(
      title: 'Nearby shelters',
      subtitle: 'Find a safe place',
      icon: Icons.home_work,
      color: Colors.teal,
      route: AppRoutes.nearby,
      onTap: onOpenNearby,
    ),
    const _QuickAction(
      title: 'Shelter QR Pass',
      subtitle: 'Show your personal check-in QR',
      icon: Icons.qr_code_2,
      color: Colors.green,
      route: AppRoutes.shelterQrPass,
    ),
    const _QuickAction(
      title: 'Report a road',
      subtitle: 'Report blocked roads',
      icon: Icons.block,
      color: Colors.orange,
      route: AppRoutes.reportBlockedRoad,
    ),
    _QuickAction(
      title: 'Ask Bantu',
      subtitle: 'Get emergency guidance',
      icon: Icons.chat,
      color: Colors.purple,
      route: AppRoutes.chatbot,
      onTap: onOpenAsk,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final actions = _actions;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: actions.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.35,
      ),
      itemBuilder: (context, index) {
        final action = actions[index];

        return Card(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              final onTap = action.onTap;
              if (onTap != null) {
                onTap();
              } else {
                Navigator.pushNamed(context, action.route);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(action.icon, color: action.color, size: 30),
                  const SizedBox(height: 8),
                  Text(
                    action.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    action.subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickAction {
  const _QuickAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.route,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String route;
  final VoidCallback? onTap;
}


