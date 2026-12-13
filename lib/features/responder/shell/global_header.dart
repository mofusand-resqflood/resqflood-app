import 'package:flutter/material.dart';

import 'network_sync_indicator.dart';
import 'panic_button.dart';

/// RQF-359: Shared responder header.
class GlobalHeader extends StatelessWidget implements PreferredSizeWidget {
  const GlobalHeader({
    super.key,
    required this.title,
    this.panicButton,
    this.networkIndicator,
    this.onProfilePressed,
    this.additionalActions = const [],
  });

  final String title;
  final Widget? panicButton;
  final Widget? networkIndicator;
  final VoidCallback? onProfilePressed;
  final List<Widget> additionalActions;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: preferredSize.height,
      titleSpacing: 16,
      title: Row(
        children: [
          Expanded(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          networkIndicator ?? const NetworkSyncIndicator(),
        ],
      ),
      actions: [
        panicButton ?? const PanicButton(),
        IconButton(
          tooltip: 'Responder Profile',
          icon: const Icon(Icons.account_circle_outlined),
          onPressed: onProfilePressed,
        ),
        ...additionalActions,
      ],
    );
  }
}
