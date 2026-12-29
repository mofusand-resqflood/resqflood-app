// ResQFlood | Shelter Manager | Needs: Zones, pins and stock match
//
// RQF-416: demand and inundation map on the Needs tab. It draws flood zones
// coloured by severity (Critical, High, Moderate) and one pin per sector with
// the stock match percentage of that sector's area card.
//
// The zone shapes and their severity are read from GeoJSON (seed or admin
// data). The app never calculates them. The stock match comes from the same
// AreaNeed rows as the area cards.
//
// RQF-341: verified flooded roads, coloured by passability, with the same
// trust badge as in the resident and responder screens.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../models/area_need.dart';
import '../../../../models/blocked_road.dart';
import '../../../../models/road_status.dart';
import '../../../../services/blocked_road_service.dart';
import '../../../../widgets/road_trust_badge.dart';

/// How bad the flooding is in a zone. Controls the zone colour.
enum FloodSeverity {
  critical('Critical', Color(0xFFB71C1C)),
  high('High', Color(0xFFEF6C00)),
  moderate('Moderate', Color(0xFFFBC02D));

  const FloodSeverity(this.label, this.color);

  final String label;
  final Color color;

  static FloodSeverity parse(Object? value) {
    final text = '$value'.trim().toLowerCase();
    return FloodSeverity.values.firstWhere(
      (severity) => severity.name == text,
      orElse: () => throw FormatException('Unknown flood severity: $value'),
    );
  }
}

/// One sector: its flood zone shape, its pin and the area card it belongs to.
class FloodSector {
  const FloodSector({
    required this.id,
    required this.name,
    required this.severity,
    required this.shelterId,
    required this.pin,
    required this.points,
  });

  final String id;
  final String name;
  final FloodSeverity severity;

  /// Same value as [AreaNeed.id], so the pin knows its area card.
  final String shelterId;
  final LatLng pin;

  /// Corners of the zone.
  final List<LatLng> points;

  /// Reads one GeoJSON Polygon feature.
  factory FloodSector.fromFeature(Map<String, dynamic> feature) {
    final properties = feature['properties'] as Map<String, dynamic>;
    final geometry = feature['geometry'] as Map<String, dynamic>;
    if (geometry['type'] != 'Polygon') {
      throw FormatException('Flood zone must be a Polygon: $geometry');
    }
    final outerRing = (geometry['coordinates'] as List).first as List;
    return FloodSector(
      id: properties['sector_id'] as String,
      name: properties['sector_name'] as String,
      severity: FloodSeverity.parse(properties['severity']),
      shelterId: properties['shelter_id'] as String,
      pin: _toLatLng(properties['pin'] as List),
      points: [for (final position in outerRing) _toLatLng(position as List)],
    );
  }

  /// GeoJSON order is longitude first, then latitude.
  static LatLng _toLatLng(List<dynamic> position) => LatLng(
        (position[1] as num).toDouble(),
        (position[0] as num).toDouble(),
      );
}

/// All sectors of one GeoJSON file.
class FloodZoneData {
  const FloodZoneData({required this.sectors, this.isSample = false});

  static const String sampleAsset =
      'assets/flood_zones/sample_flood_zones.geojson';

  final List<FloodSector> sectors;

  /// True for the demo file, so the map shows a "SAMPLE ZONES" badge.
  final bool isSample;

  factory FloodZoneData.fromGeoJson(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    return FloodZoneData(
      isSample: json['sample'] == true,
      sectors: [
        for (final feature in json['features'] as List)
          FloodSector.fromFeature(feature as Map<String, dynamic>),
      ],
    );
  }

  static Future<FloodZoneData> loadSample() async =>
      FloodZoneData.fromGeoJson(
        await rootBundle.loadString(sampleAsset, cache: false),
      );
}

class DemandInundationMap extends StatefulWidget {
  const DemandInundationMap({
    super.key,
    required this.areas,
    required this.onAreaSelected,
    this.selectedAreaId,
    this.loadZones = FloodZoneData.loadSample,
    this.loadRoads = loadVerifiedRoads,
    this.height = 260,
    this.showTiles = true,
  });

  /// The areas shown as cards under the map.
  final List<AreaNeed> areas;

  /// Called with the area of the tapped pin.
  final ValueChanged<AreaNeed> onAreaSelected;

  /// The area whose pin is highlighted.
  final String? selectedAreaId;

  final Future<FloodZoneData> Function() loadZones;
  final Future<List<BlockedRoad>> Function() loadRoads;
  final double height;

  /// Tests set this to false so no map tiles are downloaded.
  final bool showTiles;

  /// The verified roads, or the list saved on this phone when offline.
  static Future<List<BlockedRoad>> loadVerifiedRoads() async {
    try {
      return await BlockedRoadService().getVerifiedRoads().first.timeout(
        const Duration(seconds: 8),
      );
    } catch (_) {
      return (await BlockedRoadCache.read())?.roads ?? const [];
    }
  }

  @override
  State<DemandInundationMap> createState() => _DemandInundationMapState();
}

class _DemandInundationMapState extends State<DemandInundationMap> {
  late final Future<FloodZoneData> _zones = widget.loadZones();
  List<BlockedRoad> _roads = const [];

  @override
  void initState() {
    super.initState();
    _loadRoads();
  }

  /// The zones and pins stay usable when the roads cannot be loaded.
  Future<void> _loadRoads() async {
    try {
      final roads = await widget.loadRoads();
      if (!mounted) return;
      setState(() {
        _roads = [
          for (final road in roads)
            if (!road.isHazard && !road.flood.isReopened) road,
        ];
      });
    } catch (_) {}
  }

  void _onRoadTap(BlockedRoad road) {
    final flood = road.flood;
    final details = [
      ?flood.routeLabel,
      ?flood.district,
      if (flood.depthLabel != null) 'Water: ${flood.depthLabel}',
      ?flood.trend?.label,
    ].join(' · ');
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                road.roadName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  RoadChip.tier(road.displayTier),
                  RoadTrustBadge(source: road.source),
                ],
              ),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(details),
              ],
              if (flood.detourNote != null) ...[
                const SizedBox(height: 8),
                Text('Detour: ${flood.detourNote}'),
              ],
            ],
          ),
        ),
      ),
    );
  }

  AreaNeed? _areaFor(FloodSector sector) {
    for (final area in widget.areas) {
      if (area.id == sector.shelterId) return area;
    }
    return null;
  }

  void _onPinTap(FloodSector sector) {
    final area = _areaFor(sector);
    if (area != null) {
      widget.onAreaSelected(area);
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('${sector.name} has no open area to show.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('demand_inundation_map'),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: FutureBuilder<FloodZoneData>(
          future: _zones,
          builder: (context, snapshot) {
            final data = snapshot.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(context, isSample: data?.isSample ?? false),
                const SizedBox(height: 8),
                if (snapshot.hasError)
                  const Text(
                    'Could not load the flood zones.',
                    key: Key('demand_map_error'),
                  )
                else ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: widget.height,
                      width: double.infinity,
                      child: data == null
                          ? const Center(child: Text('Loading flood zones...'))
                          : _map(data.sectors),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _legend(context),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _header(BuildContext context, {required bool isSample}) {
    return Row(
      children: [
        const Icon(Icons.map_outlined),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Demand & Inundation Map',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (isSample)
          const Chip(
            key: Key('demand_map_sample_badge'),
            label: Text('SAMPLE ZONES'),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  Widget _map(List<FloodSector> sectors) {
    if (sectors.isEmpty) {
      return const Center(child: Text('No flood zones to show.'));
    }
    return FlutterMap(
      options: MapOptions(
        initialCameraFit: CameraFit.bounds(
          bounds: LatLngBounds.fromPoints([
            for (final sector in sectors) ...[sector.pin, ...sector.points],
          ]),
          padding: const EdgeInsets.all(24),
          maxZoom: 15,
        ),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        if (widget.showTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.mofusand.resqflood',
          ),
        PolygonLayer(
          polygons: [
            for (final sector in sectors)
              Polygon(
                points: sector.points,
                color: sector.severity.color.withValues(alpha: 0.35),
                borderColor: sector.severity.color,
                borderStrokeWidth: 2,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            for (final road in _roads)
              Marker(
                key: ValueKey('demand_road_${road.id}'),
                point: LatLng(road.latitude, road.longitude),
                width: FloodRoadPin.size,
                height: FloodRoadPin.size,
                child: Tooltip(
                  message:
                      '${road.roadName}, ${road.displayTier.label}, '
                      '${road.source.label}',
                  child: GestureDetector(
                    onTap: () => _onRoadTap(road),
                    child: FloodRoadPin(
                      tier: road.displayTier,
                      source: road.source,
                    ),
                  ),
                ),
              ),
            for (final sector in sectors)
              Marker(
                key: ValueKey('sector_pin_${sector.id}'),
                point: sector.pin,
                width: 64,
                height: 48,
                alignment: Alignment.topCenter,
                child: _SectorPin(
                  sector: sector,
                  stockMatchPct: _areaFor(sector)?.stockMatchPct,
                  fullnessLabel: _areaFor(sector)?.fullnessLabel,
                  isSelected: sector.shelterId == widget.selectedAreaId,
                  onTap: () => _onPinTap(sector),
                ),
              ),
          ],
        ),
        if (widget.showTiles)
          const RichAttributionWidget(
            attributions: [
              TextSourceAttribution('© OpenStreetMap contributors'),
            ],
          ),
      ],
    );
  }

  Widget _legend(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      key: const Key('demand_map_legend'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final severity in FloodSeverity.values)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: severity.color.withValues(alpha: 0.35),
                      border: Border.all(color: severity.color, width: 2),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text('${severity.label} flood zone', style: style),
                ],
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text('Pin % = stock match. Tap a pin to see its area.', style: style),
        if (_roads.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Flooded roads. Tap a road to see its details.', style: style),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final tier in PassabilityTier.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(tier.icon, size: 14, color: tier.color),
                    const SizedBox(width: 4),
                    Flexible(child: Text(tier.label, style: style)),
                  ],
                ),
              for (final source in const [
                RoadSourceType.officialJkr,
                RoadSourceType.responderVerified,
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(source.icon, size: 14, color: source.color),
                    const SizedBox(width: 4),
                    Text(source.label, style: style),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A label with the stock match, and an arrow that points at the sector.
class _SectorPin extends StatelessWidget {
  const _SectorPin({
    required this.sector,
    required this.stockMatchPct,
    required this.fullnessLabel,
    required this.isSelected,
    required this.onTap,
  });

  final FloodSector sector;
  final int? stockMatchPct;

  /// RQF-431: Nearly Full or Full, or null when the shelter has room.
  final String? fullnessLabel;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final match = stockMatchPct == null ? 'N/A' : '$stockMatchPct%';
    final label = '${sector.name}, ${sector.severity.label} flood zone, '
        'stock match $match'
        '${fullnessLabel == null ? '' : ', shelter $fullnessLabel'}';
    final background = isSelected ? Colors.black87 : Colors.white;

    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: isSelected,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: sector.severity.color, width: 3),
                    boxShadow: const [
                      BoxShadow(blurRadius: 4, color: Colors.black38),
                    ],
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Text(
                          match,
                          style: TextStyle(
                            color: isSelected ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        if (fullnessLabel != null)
                          Text(
                            fullnessLabel!,
                            style: TextStyle(
                              color: isSelected ? Colors.white : Colors.black87,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 14,
                child: OverflowBox(
                  maxHeight: 28,
                  child: Icon(
                    Icons.arrow_drop_down,
                    size: 28,
                    color: sector.severity.color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
