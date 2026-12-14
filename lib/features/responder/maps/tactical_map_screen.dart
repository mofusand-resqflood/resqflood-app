import 'package:flutter/material.dart';

import '../../../models/shelter.dart';
import '../../../models/blocked_road.dart';
import '../../../services/road_status_service.dart';
import '../home/widgets/mini_operational_map.dart';
import 'road_report_screen.dart';
import 'widgets/nearby_shelters_sheet.dart';
import 'widgets/road_detail_sheet.dart';

class TacticalMapScreen extends StatefulWidget {
  const TacticalMapScreen({super.key});

  @override
  State<TacticalMapScreen> createState() => _TacticalMapScreenState();
}

class _TacticalMapScreenState extends State<TacticalMapScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          MiniOperationalMap(
            data: MiniOperationalMapData.sample(),
            onRoadTap: (road) => _showRoadDetails(context, road),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'reportRoad',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const RoadReportScreen(),
                ),
              );
            },
            icon: const Icon(Icons.add_road),
            label: const Text('Report Road'),
            backgroundColor: Colors.orange.shade800,
            foregroundColor: Colors.white,
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'findShelters',
            onPressed: () => _openSheltersSheet(context),
            icon: const Icon(Icons.home_work),
            label: const Text('Find Shelters'),
            backgroundColor: Colors.blueGrey.shade800,
            foregroundColor: Colors.white,
          ),
        ],
      ),
    );
  }

  void _showRoadDetails(BuildContext context, BlockedRoad road) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => RoadDetailSheet(
        road: road,
        onVerify: () async {
          try {
            await RoadStatusService().verifyRoad(road.id);
            if (sheetContext.mounted) Navigator.pop(sheetContext);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Road verified successfully!'),
                  backgroundColor: Colors.green,
                ),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Error verifying road: $e'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          }
        },
      ),
    );
  }

  Future<void> _openSheltersSheet(BuildContext context) async {
    final Shelter? selectedShelter = await showModalBottomSheet<Shelter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const FractionallySizedBox(
        heightFactor: 0.7,
        child: NearbySheltersSheet(),
      ),
    );

    if (selectedShelter != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Routing to ${selectedShelter.name} (${selectedShelter.freePlaces} spaces)',
          ),
          backgroundColor: Colors.blue.shade800,
        ),
      );
    }
  }
}