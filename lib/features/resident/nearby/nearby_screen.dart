import 'package:flutter/material.dart';
import '../../../core/app_routes.dart';
import 'widgets/open_shelters_list.dart';
import 'widgets/blocked_roads_list.dart';
import 'widgets/flood_labels.dart';
import 'widgets/safest_route_card.dart';

class NearbyScreen extends StatelessWidget {
  const NearbyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = floodTexts(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.nearbyTitle)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. SAFEST ROUTE MAP
            const SafestRouteCard(),

            const SizedBox(height: 24),

            // 2. SHELTERS
            const OpenSheltersList(),

            const SizedBox(height: 24),

            // 3. ROADS: counters, filters, detours and votes (RQF-341)
            const BlockedRoadsList(),

            const SizedBox(height: 32),

            // 4. REPORT BUTTON
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pushNamed(context, AppRoutes.reportBlockedRoad);
                },
                icon: const Icon(Icons.add_road),
                label: Text(t.reportBlockedRoad),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.primary,
                  side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
