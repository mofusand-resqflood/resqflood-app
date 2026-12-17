// ResQFlood | Shelter Manager | Home: Main dashboard
import 'package:flutter/material.dart';

import 'widgets/top_need_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onPledgeTopNeed});

  final OnPledgeTopNeed? onPledgeTopNeed;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey<String>('shelter_home'),
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        TopNeedCard(onPledge: onPledgeTopNeed),
      ],
    );
  }
}