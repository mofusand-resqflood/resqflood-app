import 'package:flutter/material.dart';
import '../../../models/blocked_road.dart';
import '../../../models/road_status.dart';
import '../../../models/shelter.dart';
import '../../../services/road_status_service.dart';
import 'road_report_screen.dart';
import 'widgets/nearby_shelters_sheet.dart';
import 'widgets/road_detail_sheet.dart';
import '../home/widgets/mini_operational_map.dart';

class TacticalMapScreen extends StatefulWidget {
  const TacticalMapScreen({super.key, this.roadService});

  /// Tests pass a fake service. In the app this stays null.
  final RoadStatusService? roadService;

  @override
  State<TacticalMapScreen> createState() => _TacticalMapScreenState();
}

class _TacticalMapScreenState extends State<TacticalMapScreen> {
  late final RoadStatusService _roadService =
      widget.roadService ?? RoadStatusService();

  /// Roads from the database. Null until they load, or when loading fails.
  /// The sample roads are shown in that case.
  List<RoadStatus>? _roads;

  @override
  void initState() {
    super.initState();
    _loadRoads();
  }

  Future<void> _loadRoads() async {
    try {
      final roads = await _roadService.loadRoads();
      if (mounted) setState(() => _roads = roads);
    } catch (_) {
      // Offline or not allowed yet: keep what is on screen.
    }
  }

  MiniOperationalMapData _mapData() {
    final sample = MiniOperationalMapData.sample();
    final roads = _roads;
    if (roads == null) return sample;

    return MiniOperationalMapData(
      cases: sample.cases,
      teams: sample.teams,
      hazardZones: sample.hazardZones,
      roadClosures: [for (final road in roads) road.toBlockedRoad()],
      ppsLocations: sample.ppsLocations,
      isSample: sample.isSample,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          MiniOperationalMap(
            data: _mapData(),
            onRoadTap: (road) => _showRoadDetails(context, road),
          ),
        ],
      ),

      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'reportRoad',
            onPressed: () => _openReportScreen(context),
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

  Future<void> _openReportScreen(BuildContext context) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RoadReportScreen(service: widget.roadService),
      ),
    );
    // A new report is pending until a responder verifies it.
    await _loadRoads();
  }

  void _showRoadDetails(BuildContext context, BlockedRoad blockedRoad) {
    final messenger = ScaffoldMessenger.of(context);
    final road = RoadStatus.fromBlockedRoad(blockedRoad);
    final fromDatabase = _roads?.where((r) => r.id == road.id);
    final shown = (fromDatabase != null && fromDatabase.isNotEmpty)
        ? fromDatabase.first
        : road;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => RoadDetailSheet(
        road: shown,
        onVerify: () async {
          try {
            await _roadService.verifyRoad(shown.id);
            if (sheetContext.mounted) Navigator.pop(sheetContext);
            messenger.showSnackBar(
              const SnackBar(
                content: Text('Road verified. Residents can now see it.'),
                backgroundColor: Colors.green,
              ),
            );
            await _loadRoads();
          } on RoadStatusException catch (e) {
            messenger.showSnackBar(
              SnackBar(content: Text(e.message), backgroundColor: Colors.red),
            );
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

    if (selectedShelter != null) {
      if (!context.mounted) return;

      // RQF-377: keep the chosen PPS. The mission buttons add it to the case
      // history when the responder taps "Transporting to PPS".
      ChosenPps.choose(selectedShelter);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Destination PPS: ${selectedShelter.name} (${selectedShelter.freePlaces} spaces). '
            'It is saved when you tap Transporting to PPS.',
          ),
          backgroundColor: Colors.blue.shade800,
        ),
      );
    }
  }
}
 