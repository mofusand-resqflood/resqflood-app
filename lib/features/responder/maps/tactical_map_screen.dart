import 'package:flutter/material.dart';
import '../../../models/shelter.dart';
import 'widgets/nearby_shelters_sheet.dart';
import '../home/widgets/mini_operational_map.dart';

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
          MiniOperationalMap(data: MiniOperationalMapData.sample()),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheltersSheet(context),
        icon: const Icon(Icons.home_work),
        label: const Text('Find Shelters'),
        backgroundColor: Colors.blueGrey.shade800,
        foregroundColor: Colors.white,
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

    if (selectedShelter != null) {
      if (!context.mounted) return;

      // AC: Use the chosen PPS for Transporting to PPS
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Routing to ${selectedShelter.name} (${selectedShelter.freePlaces} spaces)'),
          backgroundColor: Colors.blue.shade800,
        ),
      );
    }
  }
}