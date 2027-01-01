// ResQFlood | First Responder | Home: Operational picture
//
// RQF-367: mini operational map on the Command Center (Home) tab.
// RQF-388: renders distinct hazard markers for electrical, swift-water and
// structural hazards on top of road closures.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../models/blocked_road.dart';
import '../../../../models/rescue_case.dart';
import '../../../../models/shelter.dart';
import '../../../../services/team_location_service.dart';

/// How dangerous a hazard zone is. Controls the zone colour.
enum HazardLevel { high, medium }

/// An area to avoid (deep water, fast current, landslide risk).
class MapHazardZone {
  const MapHazardZone({
    required this.id,
    required this.name,
    required this.points,
    this.level = HazardLevel.high,
  });

  final String id;
  final String name;

  /// Polygon corners. Needs at least 3 points to be drawn.
  final List<LatLng> points;
  final HazardLevel level;
}

/// Everything the mini map draws.
class MiniOperationalMapData {
  const MiniOperationalMapData({
    this.cases = const [],
    this.teams = const [],
    this.hazardZones = const [],
    this.roadClosures = const [],
    this.ppsLocations = const [],
    this.isSample = false,
  });

  /// Victim cases. Cases without GPS or already resolved are not pinned.
  final List<RescueCase> cases;

  /// Other rescue teams (latest broadcast position per team).
  final List<TeamLocationSnapshot> teams;
  final List<MapHazardZone> hazardZones;

  /// Verified road closures and hazard pins.
  final List<BlockedRoad> roadClosures;

  /// PPS (Pusat Pemindahan Sementara) relief centres.
  final List<Shelter> ppsLocations;

  /// True when the data is sample data, so the map shows a badge.
  final bool isSample;

  /// Cases that get a pin: has GPS and is not resolved.
  List<RescueCase> get mappableCases => cases
      .where(
        (c) =>
            c.latitude != null && c.longitude != null && c.status != 'resolved',
      )
      .toList();

  /// Open cases with no GPS, so they cannot be pinned.
  int get casesWithoutGps => cases
      .where(
        (c) =>
            c.status != 'resolved' &&
            (c.latitude == null || c.longitude == null),
      )
      .length;

  List<MapHazardZone> get drawableHazardZones =>
      hazardZones.where((z) => z.points.length >= 3).toList();

  /// Every point on the map, used to fit the camera.
  List<LatLng> get allPoints => [
    for (final c in mappableCases) LatLng(c.latitude!, c.longitude!),
    for (final t in teams) LatLng(t.latitude, t.longitude),
    for (final z in drawableHazardZones) ...z.points,
    for (final r in roadClosures) LatLng(r.latitude, r.longitude),
    for (final p in ppsLocations) LatLng(p.latitude, p.longitude),
  ];

  bool get isEmpty => allPoints.isEmpty;

  /// Sample operational picture around Skudai, Johor (near UTM).
  static MiniOperationalMapData sample() {
    final now = DateTime(2026, 12, 11, 9, 0);
    return MiniOperationalMapData(
      isSample: true,
      cases: [
        RescueCase(
          id: 'sample-case-1',
          caseRef: 'RQ-1001',
          title: 'Elderly couple trapped on roof',
          priority: 'P1',
          status: 'pending',
          latitude: 1.5625,
          longitude: 103.6360,
          isDuplicate: false,
          isOfflineSync: false,
          createdAt: now,
        ),
        RescueCase(
          id: 'sample-case-2',
          caseRef: 'RQ-1002',
          title: 'Family of 5 on second floor',
          priority: 'P2',
          status: 'assigned',
          assignedTeamId: 'TEAM-ALPHA',
          latitude: 1.5560,
          longitude: 103.6440,
          isDuplicate: false,
          isOfflineSync: false,
          createdAt: now,
        ),
        RescueCase(
          id: 'sample-case-3',
          caseRef: 'RQ-1003',
          title: 'Needs food and drinking water',
          priority: 'P3',
          status: 'pending',
          latitude: 1.5500,
          longitude: 103.6310,
          isDuplicate: false,
          isOfflineSync: false,
          createdAt: now,
        ),
        RescueCase(
          id: 'sample-case-4',
          caseRef: 'RQ-1004',
          title: 'Car stalled, driver safe',
          priority: 'P4',
          status: 'pending',
          latitude: 1.5655,
          longitude: 103.6480,
          isDuplicate: false,
          isOfflineSync: false,
          createdAt: now,
        ),
      ],
      teams: [
        TeamLocationSnapshot(
          teamId: 'TEAM-ALPHA',
          latitude: 1.5540,
          longitude: 103.6400,
          recordedAt: now,
          missionStatus: 'en_route',
        ),
        TeamLocationSnapshot(
          teamId: 'TEAM-BRAVO',
          latitude: 1.5600,
          longitude: 103.6280,
          recordedAt: now,
          missionStatus: 'idle',
        ),
      ],
      hazardZones: const [
        MapHazardZone(
          id: 'sample-hazard-1',
          name: 'Sungai Skudai overflow',
          level: HazardLevel.high,
          points: [
            LatLng(1.5590, 103.6330),
            LatLng(1.5610, 103.6390),
            LatLng(1.5570, 103.6410),
            LatLng(1.5550, 103.6350),
          ],
        ),
        MapHazardZone(
          id: 'sample-hazard-2',
          name: 'Fast current, Taman Universiti',
          level: HazardLevel.medium,
          points: [
            LatLng(1.5480, 103.6420),
            LatLng(1.5500, 103.6470),
            LatLng(1.5460, 103.6480),
          ],
        ),
      ],
      roadClosures: [
        BlockedRoad(
          id: 'sample-road-1',
          roadName: 'Jalan Pontian Lama',
          note: 'Water about 1 m deep',
          latitude: 1.5580,
          longitude: 103.6320,
          status: 'verified',
          verifiedAt: now,
        ),
        BlockedRoad(
          id: 'sample-road-2',
          roadName: 'Jalan Universiti',
          note: 'Fallen tree',
          latitude: 1.5520,
          longitude: 103.6450,
          status: 'verified',
          verifiedAt: now,
        ),
      ],
      ppsLocations: [
        Shelter(
          id: 'sample-pps-1',
          name: 'PPS Dewan Sultan Iskandar',
          address: 'UTM Johor Bahru',
          latitude: 1.5640,
          longitude: 103.6400,
          capacity: 300,
          currentOccupancy: 120,
          status: 'open',
        ),
        Shelter(
          id: 'sample-pps-2',
          name: 'PPS SK Taman Universiti',
          address: 'Taman Universiti, Skudai',
          latitude: 1.5470,
          longitude: 103.6350,
          capacity: 150,
          currentOccupancy: 150,
          status: 'full',
        ),
      ],
    );
  }
}

/// Map colours, shared by the pins and the legend.
class OperationalMapColors {
  OperationalMapColors._();

  static const team = Colors.green;
  static const pps = Colors.purple;
  static const roadClosure = Color(0xFF424242);
  static const hazardHigh = Colors.red;
  static const hazardMedium = Colors.amber;

  // RQF-388 distinct hazard colours
  static const hazardElectrical = Colors.amber;
  static const hazardWater = Colors.blue;
  static const hazardStructural = Colors.deepOrange;

  /// Same colours as the Priority Queue (RQF-368).
  static Color forPriority(String priority) {
    switch (priority) {
      case 'P1':
        return Colors.red;
      case 'P2':
        return Colors.orange;
      case 'P3':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  static Color forHazard(HazardLevel level) =>
      level == HazardLevel.high ? hazardHigh : hazardMedium;

  /// RQF-388 hazard type colour.
  static Color forHazardType(String? hazardType) {
    switch (hazardType) {
      case 'fallen_power_line':
      case 'live_wire':
        return hazardElectrical;
      case 'strong_current':
        return hazardWater;
      case 'collapsed_structure':
      case 'culvert_damage':
        return hazardStructural;
      default:
        return roadClosure;
    }
  }
}

class MiniOperationalMap extends StatelessWidget {
  const MiniOperationalMap({
    super.key,
    required this.data,
    this.height = 260,
    this.showTiles = true,
    this.onCaseTap,
    this.onRoadTap,
  });

  final MiniOperationalMapData data;
  final double height;

  /// Tests set this to false so no map tiles are downloaded.
  final bool showTiles;

  /// Called when a victim pin is tapped. Defaults to a short SnackBar.
  final ValueChanged<RescueCase>? onCaseTap;

  /// RQF-378 / RQF-388: called when a road or hazard marker is tapped.
  final ValueChanged<BlockedRoad>? onRoadTap;

  /// Centre used when there is nothing to show (UTM Johor Bahru).
  static const defaultCenter = LatLng(1.5590, 103.6380);

  static IconData _hazardIcon(String? hazardType) {
    switch (hazardType) {
      case 'fallen_power_line':
        return Icons.power_off;
      case 'live_wire':
        return Icons.bolt;
      case 'strong_current':
        return Icons.waves;
      case 'collapsed_structure':
        return Icons.foundation;
      case 'culvert_damage':
        return Icons.water_damage;
      default:
        return Icons.block;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      key: const Key('mini_operational_map'),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.map_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Operational Map', style: textTheme.titleMedium),
                ),
                if (data.isSample)
                  const Chip(
                    key: Key('mini_map_sample_badge'),
                    label: Text('SAMPLE DATA'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: height,
                width: double.infinity,
                child: _map(context),
              ),
            ),
            if (data.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'No cases, teams or hazards to show yet.',
                  key: Key('mini_map_empty'),
                ),
              ),
            const SizedBox(height: 10),
            _legend(),
            if (data.casesWithoutGps > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${data.casesWithoutGps} open case(s) have no GPS and '
                  'are not on the map.',
                  key: const Key('mini_map_no_gps_note'),
                  style: textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _map(BuildContext context) {
    final points = data.allPoints;

    return FlutterMap(
      options: MapOptions(
        initialCenter: points.isEmpty ? defaultCenter : points.first,
        initialZoom: 14,
        initialCameraFit: points.length > 1
            ? CameraFit.bounds(
                bounds: LatLngBounds.fromPoints(points),
                padding: const EdgeInsets.all(32),
                maxZoom: 16,
              )
            : null,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        if (showTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.mofusand.resqflood',
          ),
        PolygonLayer(
          key: const Key('mini_map_hazard_layer'),
          polygons: [
            for (final zone in data.drawableHazardZones)
              Polygon(
                points: zone.points,
                color: OperationalMapColors.forHazard(zone.level)
                    .withValues(alpha: 0.25),
                borderColor: OperationalMapColors.forHazard(zone.level),
                borderStrokeWidth: 2,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            // RQF-378 / RQF-388: road closures and distinct hazard pins.
            for (final road in data.roadClosures)
              Marker(
                key: ValueKey('road-closure-${road.id}'),
                point: LatLng(road.latitude, road.longitude),
                width: road.isHazard ? 34 : 30,
                height: road.isHazard ? 34 : 30,
                child: GestureDetector(
                  onTap: onRoadTap == null ? null : () => onRoadTap!(road),
                  child: _RoundMarker(
                    icon: road.isHazard
                        ? _hazardIcon(road.hazardType)
                        : Icons.block,
                    color: road.isHazard
                        ? OperationalMapColors.forHazardType(road.hazardType)
                        : OperationalMapColors.roadClosure,
                    tooltip: road.isHazard
                        ? 'Hazard: ${road.hazardLabel} (${road.severity.toUpperCase()})'
                              '${road.note.isEmpty ? '' : ' - ${road.note}'}'
                        : 'Road closed: ${road.roadName}'
                              '${road.note.isEmpty ? '' : ' (${road.note})'}',
                  ),
                ),
              ),
            for (final pps in data.ppsLocations)
              Marker(
                key: ValueKey('pps-marker-${pps.id}'),
                point: LatLng(pps.latitude, pps.longitude),
                width: 32,
                height: 32,
                child: _RoundMarker(
                  icon: Icons.night_shelter,
                  // RQF-431: orange when nearly full, red when full.
                  color: pps.status == 'open'
                      ? OperationalMapColors.pps
                      : pps.statusColor,
                  tooltip:
                      '${pps.name}: ${pps.freePlaces} of ${pps.capacity} '
                      'places free (${pps.statusLabel})',
                ),
              ),
            for (final team in data.teams)
              Marker(
                key: ValueKey('team-marker-${team.teamId}'),
                point: LatLng(team.latitude, team.longitude),
                width: 32,
                height: 32,
                child: _RoundMarker(
                  icon: Icons.directions_boat,
                  color: OperationalMapColors.team,
                  tooltip:
                      'Team ${team.teamId}'
                      '${team.missionStatus == null ? '' : ': ${team.missionStatus}'}',
                ),
              ),
            // Case pins last so they are drawn on top.
            for (final rescueCase in data.mappableCases)
              Marker(
                key: ValueKey('case-pin-${rescueCase.id}'),
                point: LatLng(rescueCase.latitude!, rescueCase.longitude!),
                width: 36,
                height: 36,
                alignment: Alignment.topCenter,
                child: _CasePin(
                  rescueCase: rescueCase,
                  onTap: () => _onCaseTap(context, rescueCase),
                ),
              ),
          ],
        ),
        if (showTiles)
          const RichAttributionWidget(
            attributions: [
              TextSourceAttribution('© OpenStreetMap contributors'),
            ],
          ),
      ],
    );
  }

  void _onCaseTap(BuildContext context, RescueCase rescueCase) {
    final handler = onCaseTap;
    if (handler != null) {
      handler(rescueCase);
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          '${rescueCase.priority} ${rescueCase.caseRef}: ${rescueCase.title}',
        ),
      ),
    );
  }

  Widget _legend() {
    final cases = data.mappableCases;
    int count(String p) => cases.where((c) => c.priority == p).length;
    final p4 = cases
        .where((c) => !const ['P1', 'P2', 'P3'].contains(c.priority))
        .length;

    return Wrap(
      key: const Key('mini_map_legend'),
      spacing: 12,
      runSpacing: 6,
      children: [
        _LegendItem(
          key: const Key('legend-p1'),
          icon: Icons.location_on,
          color: OperationalMapColors.forPriority('P1'),
          label: 'P1 (${count('P1')})',
        ),
        _LegendItem(
          key: const Key('legend-p2'),
          icon: Icons.location_on,
          color: OperationalMapColors.forPriority('P2'),
          label: 'P2 (${count('P2')})',
        ),
        _LegendItem(
          key: const Key('legend-p3'),
          icon: Icons.location_on,
          color: OperationalMapColors.forPriority('P3'),
          label: 'P3 (${count('P3')})',
        ),
        _LegendItem(
          key: const Key('legend-p4'),
          icon: Icons.location_on,
          color: OperationalMapColors.forPriority('P4'),
          label: 'P4 ($p4)',
        ),
        _LegendItem(
          key: const Key('legend-teams'),
          icon: Icons.directions_boat,
          color: OperationalMapColors.team,
          label: 'Teams (${data.teams.length})',
        ),
        _LegendItem(
          key: const Key('legend-hazards'),
          icon: Icons.warning_amber_rounded,
          color: OperationalMapColors.hazardHigh,
          label: 'Hazard zones (${data.drawableHazardZones.length})',
        ),
        _LegendItem(
          key: const Key('legend-roads'),
          icon: Icons.block,
          color: OperationalMapColors.roadClosure,
          label: 'Road closures (${data.roadClosures.length})',
        ),
        _LegendItem(
          key: const Key('legend-pps'),
          icon: Icons.night_shelter,
          color: OperationalMapColors.pps,
          label: 'PPS (${data.ppsLocations.length})',
        ),
      ],
    );
  }
}

class _CasePin extends StatelessWidget {
  const _CasePin({required this.rescueCase, required this.onTap});

  final RescueCase rescueCase;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = OperationalMapColors.forPriority(rescueCase.priority);
    return Tooltip(
      message: '${rescueCase.priority} ${rescueCase.caseRef}',
      child: GestureDetector(
        onTap: onTap,
        child: Icon(
          Icons.location_on,
          size: 36,
          color: color,
          shadows: const [Shadow(blurRadius: 3, color: Colors.black45)],
          semanticLabel:
              'Case ${rescueCase.caseRef}, priority ${rescueCase.priority}',
        ),
      ),
    );
  }
}

class _RoundMarker extends StatelessWidget {
  const _RoundMarker({
    required this.icon,
    required this.color,
    required this.tooltip,
  });

  final IconData icon;
  final Color color;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black38)],
        ),
        child: Icon(
          icon,
          size: 16,
          color: Colors.white,
          semanticLabel: tooltip,
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
