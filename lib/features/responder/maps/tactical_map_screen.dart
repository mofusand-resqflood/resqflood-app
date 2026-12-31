// ResQFlood | First Responder | Maps: Tactical map
//
// RQF-375: full-screen tactical map (flutter_map + OpenStreetMap tiles).
// - Shows the responder's own live position (blue dot).
// - Shows open SOS cases as pins coloured by priority.
// - Shows Hotspots Detected (3+ open cases within 300m).
// RQF-376: suggested route avoiding impassable roads.
// RQF-378: road reports drawn on the map, tap opens details, Report Road action.
// RQF-377: Find Shelters action and chosen PPS.
// RQF-386: Offline Map action.
// RQF-388: Tag Hazard action + distinct hazard markers + hazard updates.
// RQF-341: road pins coloured by passability with a trust icon, flood status
// updates, roads that residents want checked again, routes per vehicle.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../models/blocked_road.dart';
import '../../../models/rescue_case.dart';
import '../../../models/road_status.dart';
import '../../../models/shelter.dart';
import '../../../services/case_service.dart';
import '../../../services/hotspot_service.dart';
import '../../../services/osrm_route_service.dart';
import '../../../services/road_status_service.dart';
import '../../../widgets/road_trust_badge.dart';
import '../home/widgets/mini_operational_map.dart';
import '../offline/sector_map_pack_screen.dart';
import '../requests/case_details_screen.dart';
import 'road_report_screen.dart';
import 'widgets/hotspot_layer.dart';
import 'widgets/nearby_shelters_sheet.dart';
import 'widgets/road_detail_sheet.dart';
import 'widgets/suggested_route_panel.dart';

class TacticalMapScreen extends StatefulWidget {
  const TacticalMapScreen({
    super.key,
    this.roadService,
    this.casesStream,
    this.cachedCasesLoader,
    this.positionStream,
    this.onOpenCase,
    this.showTiles = true,
    this.hotspotService = const HotspotService(),
  });

  final RoadStatusService? roadService;
  final Stream<List<RescueCase>> Function()? casesStream;
  final Future<List<RescueCase>> Function()? cachedCasesLoader;
  final Stream<LatLng>? positionStream;
  final ValueChanged<RescueCase>? onOpenCase;
  final bool showTiles;
  final HotspotService hotspotService;

  static const defaultCenter = LatLng(1.5590, 103.6380);

  @override
  State<TacticalMapScreen> createState() => _TacticalMapScreenState();
}

class _TacticalMapScreenState extends State<TacticalMapScreen> {
  late final RoadStatusService _roadService =
      widget.roadService ?? RoadStatusService();
  final MapController _mapController = MapController();

  List<RoadStatus>? _roads;

  List<RescueCase> _cases = const [];
  List<Hotspot> _hotspots = const [];
  bool _casesLoaded = false;
  bool _showingSavedCases = false;
  bool _showHotspots = true;
  LatLng? _myPosition;
  String? _locationNote;
  bool _mapReady = false;
  bool _cameraFitted = false;

  // RQF-376: suggested route avoiding impassable roads.
  bool _showRoutePanel = false;
  RouteComparison? _activeRoute;
  LatLng? _fittedDestination;

  StreamSubscription<List<RescueCase>>? _casesSub;
  StreamSubscription<LatLng>? _positionSub;
  StreamSubscription<List<RoadStatus>>? _roadsSub;

  @override
  void initState() {
    super.initState();
    _loadRoads();
    _listenToRoads();
    _listenToCases();
    _listenToPosition();
  }

  @override
  void dispose() {
    _roadsSub?.cancel();
    _casesSub?.cancel();
    _positionSub?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadRoads() async {
    try {
      final roads = await _roadService.loadRoads();
      if (mounted) setState(() => _roads = roads);
    } catch (_) {}
  }

  void _listenToRoads() {
    try {
      _roadsSub = _roadService.watchRoads().listen(
            (roads) {
          if (mounted) setState(() => _roads = roads);
        },
        onError: (_) => _loadRoads(),
      );
    } catch (_) {
      // Tests without Supabase initialized fall back to _loadRoads()
    }
  }

  void _listenToCases() {
    final stream = widget.casesStream?.call() ?? CaseService().getCases();
    _casesSub = stream.listen(
          (cases) => _setCases(cases, saved: false),
      onError: (Object _) => _loadSavedCases(),
    );
  }

  Future<void> _loadSavedCases() async {
    if (_casesLoaded && !_showingSavedCases) return;
    try {
      final loader =
          widget.cachedCasesLoader ?? () => CaseService().getCachedCases();
      final saved = await loader();
      _setCases(saved, saved: true);
    } catch (_) {
      if (mounted) setState(() => _casesLoaded = true);
    }
  }

  void _setCases(List<RescueCase> cases, {required bool saved}) {
    if (!mounted) return;
    final open = HotspotService.mappableCases(cases);
    setState(() {
      _cases = cases;
      _hotspots = widget.hotspotService.detect(open);
      _casesLoaded = true;
      _showingSavedCases = saved;
    });
    _fitCameraOnce();
  }

  int get _casesWithoutGps => _cases
      .where(
        (c) =>
    c.status != 'resolved' &&
        (c.latitude == null || c.longitude == null),
  )
      .length;

  void _listenToPosition() {
    final stream = widget.positionStream ?? _devicePosition();
    _positionSub = stream.listen(
          (position) {
        if (!mounted) return;
        setState(() {
          _myPosition = position;
          _locationNote = null;
        });
        _fitCameraOnce();
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _locationNote = error is _LocationProblem
              ? error.message
              : 'Your position is not available right now.';
        });
      },
    );
  }

  static Stream<LatLng> _devicePosition() async* {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const _LocationProblem(
        'Location is off. Turn it on to see your position.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const _LocationProblem(
        'Location permission is denied. Allow it to see your position.',
      );
    }
    yield* Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).map((p) => LatLng(p.latitude, p.longitude));
  }

  void _fitCameraOnce() {
    if (!_mapReady || _cameraFitted) return;
    final points = [
      for (final c in HotspotService.mappableCases(_cases))
        LatLng(c.latitude!, c.longitude!),
      ?_myPosition,
    ];
    if (points.isEmpty) return;
    _cameraFitted = true;
    if (points.length == 1) {
      _mapController.move(points.first, 15);
    } else {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.fromLTRB(40, 160, 40, 180),
          maxZoom: 16,
        ),
      );
    }
  }

  void _centreOnMe(BuildContext context) {
    final me = _myPosition;
    if (me == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_locationNote ?? 'Your position is not available yet.'),
        ),
      );
      return;
    }
    _mapController.move(me, 16);
  }

  void _zoomToHotspot(BuildContext context, Hotspot hotspot) {
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([
          for (final c in hotspot.cases) LatLng(c.latitude!, c.longitude!),
          hotspot.center,
        ]),
        padding: const EdgeInsets.fromLTRB(60, 180, 60, 200),
        maxZoom: 17,
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Hotspot: ${hotspot.count} cases within '
              '${hotspot.radiusMeters.round()} m. Tap a pin to open Case Details.',
        ),
      ),
    );
  }

  void _openCase(BuildContext context, RescueCase rescueCase) {
    final callback = widget.onOpenCase;
    if (callback != null) {
      callback(rescueCase);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CaseDetailsScreen(caseId: rescueCase.id),
      ),
    );
  }

  IconData _tacticalHazardIcon(String? hazardType) {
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
        return Icons.warning_amber_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('tactical_map_screen'),
      body: Stack(
        children: [
          Positioned.fill(child: _map(context)),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: _overlayCard(context),
          ),
          if (_showRoutePanel)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                ),
                child: _buildSuggestedRoutePanel(),
              ),
            ),
        ],
      ),
      // RQF-388: consolidated actions to reduce FAB crowding.
      floatingActionButton: _showRoutePanel
          ? null
          : Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            key: const Key('my_position_button'),
            heroTag: 'myPosition',
            tooltip: 'Centre on my position',
            onPressed: () => _centreOnMe(context),
            backgroundColor: Colors.white,
            foregroundColor: Colors.blue.shade800,
            child: const Icon(Icons.my_location),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            key: const Key('quick_actions_button'),
            heroTag: 'mapQuickActions',
            onPressed: () => _openActionsSheet(context),
            icon: const Icon(Icons.apps),
            label: const Text('Actions'),
            backgroundColor: Colors.blueGrey.shade800,
            foregroundColor: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestedRoutePanel() {
    final me = _myPosition;
    final chosenShelter = ChosenPps.current.value;

    // Most urgent first (P1 before P4), then the nearest.
    double metres(RescueCase c) => me == null
        ? 0
        : const Distance().as(
            LengthUnit.Meter,
            me,
            LatLng(c.latitude!, c.longitude!),
          );
    final cases = [...HotspotService.mappableCases(_cases)]
      ..sort((a, b) {
        final byPriority = a.priority.compareTo(b.priority);
        return byPriority != 0 ? byPriority : metres(a).compareTo(metres(b));
      });

    // Verified roads that are closed to some vehicle or partly flooded. The
    // panel uses the chosen vehicle to avoid them or to show a caution.
    final avoidAreas = <AvoidArea>[
      for (final road in _roads ?? const <RoadStatus>[])
        if (road.isVerified &&
            !road.flood.isReopened &&
            (road.isImpassable ||
                (road.flood.passability != null &&
                    road.flood.passability != PassabilityTier.passable)))
          AvoidArea.fromBlockedRoad(road.toBlockedRoad()),
    ];

    return SuggestedRoutePanel(
      origin: me,
      victims: [
        for (final c in cases)
          RouteVictim(
            id: c.id,
            label: '${c.priority} ${c.caseRef}: ${c.title}',
            position: LatLng(c.latitude!, c.longitude!),
          ),
      ],
      ppsDestination: chosenShelter != null
          ? LatLng(chosenShelter.latitude, chosenShelter.longitude)
          : null,
      ppsLabel: chosenShelter?.name ?? 'Choose a PPS via Find Shelters',
      avoidAreas: avoidAreas,
      onRouteChanged: (comparison) {
        if (!mounted) return;
        setState(() => _activeRoute = comparison);
        if (comparison == null || comparison.safe.points.length < 2) return;
        // Move the map once per destination, not on every re-route.
        final destination = comparison.safe.points.last;
        if (destination == _fittedDestination || !_mapReady) return;
        _fittedDestination = destination;
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(comparison.safe.points),
            padding: const EdgeInsets.fromLTRB(48, 160, 48, 280),
            maxZoom: 16,
          ),
        );
      },
      onClose: () => setState(() {
        _showRoutePanel = false;
        _activeRoute = null;
        _fittedDestination = null;
      }),
    );
  }

  Widget _map(BuildContext context) {
    final openCases = HotspotService.mappableCases(_cases);

    // Deduplicate roads/hazards by id so Marker keys are always unique.
    final uniqueRoads = <String, RoadStatus>{
      for (final road in _roads ?? const <RoadStatus>[]) road.id: road,
    }.values;

    // Also deduplicate case pins by id.
    final uniqueCases = <String, RescueCase>{
      for (final c in openCases) c.id: c,
    }.values.toList();
    final pinsInDrawOrder = List<RescueCase>.of(uniqueCases)
      ..sort((a, b) => b.priority.compareTo(a.priority));

    return FlutterMap(
      key: const Key('tactical_map'),
      mapController: _mapController,
      options: MapOptions(
        initialCenter: TacticalMapScreen.defaultCenter,
        initialZoom: 14,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onMapReady: () {
          _mapReady = true;
          _fitCameraOnce();
        },
      ),
      children: [
        if (widget.showTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.mofusand.resqflood',
          ),
        if (_showHotspots)
          HotspotLayer(
            hotspots: _hotspots,
            onHotspotTap: (hotspot) => _zoomToHotspot(context, hotspot),
          ),
        if (_activeRoute != null)
          PolylineLayer(
            polylines: [
              // Show the original blocked route faintly when a bypass is found.
              if (_activeRoute!.status == SafeRouteStatus.alternativeFound)
                Polyline(
                  points: _activeRoute!.original.points,
                  strokeWidth: 4,
                  color: Colors.red.withValues(alpha: 0.45),
                ),
              Polyline(
                points: _activeRoute!.safe.points,
                strokeWidth: 5,
                color:
                    _activeRoute!.isFallback || _activeRoute!.safe.isEstimate
                    ? Colors.orange.shade700
                    : Colors.blue.shade700,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            // RQF-378 / RQF-388: road reports and distinct hazard pins.
            for (final road in uniqueRoads)
              Marker(
                key: ValueKey('tactical-road-${road.id}'),
                point: LatLng(road.latitude, road.longitude),
                width: road.isHazard ? 34 : FloodRoadPin.size,
                height: road.isHazard ? 34 : FloodRoadPin.size,
                child: GestureDetector(
                  onTap: () => _showRoadDetails(context, road.toBlockedRoad()),
                  child: Tooltip(
                    message: road.isHazard
                        ? 'Hazard: ${road.hazardLabel} (${road.severity.toUpperCase()})'
                        : 'Road: ${road.roadName} (${road.displayTier.label}, '
                              '${road.source.label})',
                    child: !road.isHazard
                        ? FloodRoadPin(
                            tier: road.displayTier,
                            source: road.source,
                          )
                        : Container(
                      decoration: BoxDecoration(
                        color: OperationalMapColors.forHazardType(
                          road.hazardType,
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Icon(
                        _tacticalHazardIcon(road.hazardType),
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            if (_myPosition != null)
              Marker(
                key: const Key('my_position_marker'),
                point: _myPosition!,
                width: 26,
                height: 26,
                child: Tooltip(
                  message: 'My position',
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.blue.shade700,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                        BoxShadow(blurRadius: 6, color: Colors.black38),
                      ],
                    ),
                  ),
                ),
              ),
            for (final rescueCase in pinsInDrawOrder)
              Marker(
                key: ValueKey('tactical-case-pin-${rescueCase.id}'),
                point: LatLng(rescueCase.latitude!, rescueCase.longitude!),
                width: 40,
                height: 40,
                alignment: Alignment.topCenter,
                child: _TacticalCasePin(
                  rescueCase: rescueCase,
                  onTap: () => _openCase(context, rescueCase),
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

  Widget _overlayCard(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final openCount = HotspotService.mappableCases(_cases).length;
    final noGps = _casesWithoutGps;
    final recheck = [
      for (final road in _roads ?? const <RoadStatus>[])
        if (road.flood.needsRecheck) road,
    ];

    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.map),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tactical Map',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (!_casesLoaded)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Text(
                    '$openCount open case(s)',
                    key: const Key('tactical_case_count'),
                    style: textTheme.bodySmall,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  key: const Key('hotspot_toggle'),
                  avatar: const Icon(Icons.local_fire_department, size: 18),
                  label: Text('Hotspots Detected (${_hotspots.length})'),
                  selected: _showHotspots,
                  onSelected: (on) => setState(() => _showHotspots = on),
                  visualDensity: VisualDensity.compact,
                ),
                for (final p in const ['P1', 'P2', 'P3', 'P4'])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on,
                        size: 16,
                        color: OperationalMapColors.forPriority(p),
                      ),
                      Text(p, style: textTheme.bodySmall),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              key: const Key('road_tier_legend'),
              spacing: 8,
              children: [
                for (final (tier, label) in const [
                  (PassabilityTier.closedAll, 'Closed'),
                  (PassabilityTier.closedLight, '4WD only'),
                  (PassabilityTier.oneLane, 'One lane'),
                  (PassabilityTier.passable, 'Passable'),
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 12, color: tier.color),
                      const SizedBox(width: 2),
                      Text(label, style: textTheme.bodySmall),
                    ],
                  ),
              ],
            ),
            if (recheck.isNotEmpty)
              InkWell(
                onTap: () {
                  final road = recheck.first;
                  _mapController.move(LatLng(road.latitude, road.longitude), 16);
                  _showRoadDetails(context, road.toBlockedRoad());
                },
                child: _note(
                  context,
                  const Key('tactical_recheck_note'),
                  Icons.how_to_vote_outlined,
                  '${recheck.length} road(s) to check again, residents '
                  'disagree. Tap to open.',
                ),
              ),
            if (_showingSavedCases)
              _note(
                context,
                const Key('tactical_saved_cases_note'),
                Icons.cloud_off,
                'Weak signal: showing cases saved on this phone.',
              ),
            if (_locationNote != null)
              _note(
                context,
                const Key('tactical_location_note'),
                Icons.location_off,
                _locationNote!,
              ),
            if (noGps > 0)
              _note(
                context,
                const Key('tactical_no_gps_note'),
                Icons.info_outline,
                '$noGps open case(s) have no GPS and are not on the map.',
              ),
          ],
        ),
      ),
    );
  }

  Widget _note(BuildContext context, Key key, IconData icon, String text) {
    return Padding(
      key: key,
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.grey.shade700),
          const SizedBox(width: 4),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // RQF-388 consolidated quick actions sheet
  // ---------------------------------------------------------------------

  Future<void> _openActionsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('action_suggested_route'),
              leading: const Icon(
                Icons.alt_route,
                color: Colors.blue,
              ),
              title: const Text('Suggested Route'),
              subtitle: const Text(
                'Route to victim or PPS avoiding blocked roads',
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                setState(() => _showRoutePanel = true);
              },
            ),
            ListTile(
              key: const Key('action_tag_hazard'),
              leading: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.red,
              ),
              title: const Text('Tag Hazard'),
              subtitle: const Text(
                'Fallen power line, live wire, strong current, collapse, culvert',
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _openTagHazardDialog(context);
              },
            ),
            ListTile(
              key: const Key('action_report_road'),
              leading: const Icon(
                Icons.add_road,
                color: Colors.orange,
              ),
              title: const Text('Report Road'),
              subtitle: const Text('Report a blocked road'),
              onTap: () {
                Navigator.pop(sheetContext);
                _openReportScreen(context);
              },
            ),
            ListTile(
              key: const Key('action_find_shelters'),
              leading: const Icon(
                Icons.home_work,
                color: Colors.blueGrey,
              ),
              title: const Text('Find Shelters'),
              subtitle: const Text('Nearby PPS with free spaces'),
              onTap: () {
                Navigator.pop(sheetContext);
                _openSheltersSheet(context);
              },
            ),
            ListTile(
              key: const Key('action_offline_map'),
              leading: const Icon(
                Icons.download_for_offline,
                color: Colors.indigo,
              ),
              title: const Text('Offline Map'),
              subtitle: const Text('Download sector map for no-signal areas'),
              onTap: () {
                Navigator.pop(sheetContext);
                Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const SectorMapPackScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Existing flows
  // ---------------------------------------------------------------------

  Future<void> _openReportScreen(BuildContext context) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RoadReportScreen(service: widget.roadService),
      ),
    );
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
        onUpdateFlood: (flood) async {
          try {
            final outcome = await _roadService.updateFloodStatus(
              road: shown,
              flood: flood,
            );
            if (sheetContext.mounted) Navigator.pop(sheetContext);
            final saved = outcome == RoadReportOutcome.sent;
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  saved
                      ? 'Flood status saved. Residents can now see it.'
                      : 'Offline: flood status saved and will be sent later.',
                ),
                backgroundColor: saved ? Colors.green : Colors.orange,
              ),
            );
            await _loadRoads();
          } on RoadStatusException catch (e) {
            // In front of the sheet, which stays open.
            if (!sheetContext.mounted) return;
            await showDialog<void>(
              context: sheetContext,
              builder: (dialogContext) => AlertDialog(
                content: Text(e.message),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('OK'),
                  ),
                ],
              ),
            );
          }
        },
        onUpdateHazard: ({
          required String hazardType,
          required String severity,
          required String note,
          String? infrastructureTag,
        }) async {
          await _roadService.updateHazard(
            roadId: shown.id,
            hazardType: hazardType,
            severity: severity,
            note: note,
            infrastructureTag: infrastructureTag,
          );
          await _loadRoads();
        },
      ),
    );
  }

  Future<void> _openTagHazardDialog(BuildContext context) async {
    final mapCenter = _mapReady
        ? _mapController.camera.center
        : TacticalMapScreen.defaultCenter;

    final result = await showDialog<RoadReportResult>(
      context: context,
      builder: (_) => _TagHazardDialog(
        service: _roadService,
        initialLatitude: mapCenter.latitude,
        initialLongitude: mapCenter.longitude,
      ),
    );

    if (result == null || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.outcome == RoadReportOutcome.savedOffline
              ? 'Offline: hazard queued for sync.'
              : 'Hazard pin shared with teams and residents.',
        ),
        backgroundColor: result.outcome == RoadReportOutcome.savedOffline
            ? Colors.orange
            : Colors.green,
      ),
    );
    await _loadRoads();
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

class _LocationProblem implements Exception {
  const _LocationProblem(this.message);
  final String message;
}

class _TacticalCasePin extends StatelessWidget {
  const _TacticalCasePin({required this.rescueCase, required this.onTap});

  final RescueCase rescueCase;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = OperationalMapColors.forPriority(rescueCase.priority);
    return Tooltip(
      message:
      '${rescueCase.priority} ${rescueCase.caseRef}: '
          '${rescueCase.title}',
      child: GestureDetector(
        onTap: onTap,
        child: Icon(
          Icons.location_on,
          size: 40,
          color: color,
          shadows: const [Shadow(blurRadius: 3, color: Colors.black45)],
          semanticLabel:
          'Case ${rescueCase.caseRef}, priority ${rescueCase.priority}. '
              'Opens Case Details.',
        ),
      ),
    );
  }
}

/// RQF-388: Tag Hazard dialog that opens immediately, using the map centre
/// as a fallback and refining with GPS in the background.
class _TagHazardDialog extends StatefulWidget {
  const _TagHazardDialog({
    required this.service,
    required this.initialLatitude,
    required this.initialLongitude,
  });

  final RoadStatusService service;
  final double initialLatitude;
  final double initialLongitude;

  @override
  State<_TagHazardDialog> createState() => _TagHazardDialogState();
}

class _TagHazardDialogState extends State<_TagHazardDialog> {
  String _hazardType = RoadStatus.hazardTypes.first;
  String _severity = 'high';
  String? _infraTag;
  late double _lat;
  late double _lng;
  bool _fetchingGps = true;
  bool _submitting = false;

  final _roadController = TextEditingController();
  final _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _lat = widget.initialLatitude;
    _lng = widget.initialLongitude;
    _tryGps();
  }

  Future<void> _tryGps() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings:
        const LocationSettings(timeLimit: Duration(seconds: 5)),
      );
      if (mounted) {
        setState(() {
          _lat = pos.latitude;
          _lng = pos.longitude;
          _fetchingGps = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _fetchingGps = false);
    }
  }

  @override
  void dispose() {
    _roadController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    setState(() => _submitting = true);

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      final result = await widget.service.reportHazard(
        hazardType: _hazardType,
        severity: _severity,
        roadName: _roadController.text.trim(),
        note: _noteController.text.trim(),
        latitude: _lat,
        longitude: _lng,
        infrastructureTag: _infraTag,
      );
      if (mounted) navigator.pop(result);
    } on RoadStatusException catch (e) {
      if (mounted) {
        navigator.pop(); // close the dialog
        messenger.showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    } catch (_) {
      if (mounted) {
        navigator.pop(); // close the dialog
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not tag hazard. Please retry.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tag Hazard Pin'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _fetchingGps
                  ? 'Location: using map centre (${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)}). Refining with GPS...'
                  : 'Location: ${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            const Text(
              'Do not include victim personal data (names, phone numbers, NRIC).',
              style: TextStyle(fontSize: 12, color: Colors.deepOrange),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('hazard_type_$_hazardType'),
              initialValue: _hazardType,
              decoration: const InputDecoration(
                labelText: 'Hazard Type',
                border: OutlineInputBorder(),
              ),
              items: RoadStatus.hazardTypes
                  .map((t) => DropdownMenuItem(
                value: t,
                child: Text(t.replaceAll('_', ' ').toUpperCase()),
              ))
                  .toList(),
              onChanged: (v) =>
                  setState(() => _hazardType = v ?? _hazardType),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('severity_$_severity'),
              initialValue: _severity,
              decoration: const InputDecoration(
                labelText: 'Severity',
                border: OutlineInputBorder(),
              ),
              items: RoadStatus.severities
                  .map((s) => DropdownMenuItem(
                value: s,
                child: Text(s.toUpperCase()),
              ))
                  .toList(),
              onChanged: (v) =>
                  setState(() => _severity = v ?? _severity),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              key: ValueKey('infra_${_infraTag ?? "none"}'),
              initialValue: _infraTag,
              decoration: const InputDecoration(
                labelText: 'Infrastructure Tag',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('None'),
                ),
                ...RoadStatus.infrastructureTags.map(
                      (tag) => DropdownMenuItem<String?>(
                    value: tag,
                    child: Text(tag.replaceAll('_', ' ').toUpperCase()),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _infraTag = v),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _roadController,
              decoration: const InputDecoration(
                labelText: 'Location / Road Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Hazard Note',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _publish,
          child: Text(_submitting ? 'Publishing...' : 'Publish Hazard'),
        ),
      ],
    );
  }
}