// ResQFlood | First Responder | Maps: Tactical map
//
// RQF-375: full-screen tactical map (flutter_map + OpenStreetMap tiles).
// - Shows the responder's own live position (blue dot).
// - Shows open SOS cases as pins coloured by priority (P1 red, P2 orange,
//   P3 blue, P4 grey). Tapping a pin opens Case Details.
// - Shows the "Hotspots Detected" layer: 3 or more open cases within 300 m
//   (HotspotService), drawn by HotspotLayer. It can be switched off.
//
// RQF-378 (kept): road reports are drawn on the map, tapping one opens the
// road details (verify), and the Report Road button stays.
// RQF-377 (kept): Find Shelters button and the chosen PPS.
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
import '../../../services/road_status_service.dart';
import '../home/widgets/mini_operational_map.dart';
import '../offline/sector_map_pack_screen.dart';
import '../requests/case_details_screen.dart';
import 'road_report_screen.dart';
import 'widgets/hotspot_layer.dart';
import 'widgets/nearby_shelters_sheet.dart';
import 'widgets/road_detail_sheet.dart';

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

  /// Tests pass a fake service. In the app this stays null.
  final RoadStatusService? roadService;

  /// RQF-375: live cases. In the app this stays null and the cases come
  /// from the Supabase cases table (CaseService). Tests pass fake cases.
  final Stream<List<RescueCase>> Function()? casesStream;

  /// RQF-375: cases saved on the phone, used when the live cases cannot
  /// load (weak signal). In the app this stays null (CaseService cache).
  final Future<List<RescueCase>> Function()? cachedCasesLoader;

  /// RQF-375: my live position. In the app this stays null and the GPS
  /// (geolocator) is used. Tests pass a fake position.
  final Stream<LatLng>? positionStream;

  /// RQF-375: called when a case pin is tapped. In the app this stays null
  /// and Case Details opens. Tests pass a callback.
  final ValueChanged<RescueCase>? onOpenCase;

  /// Tests set this to false so no map tiles are downloaded.
  final bool showTiles;

  final HotspotService hotspotService;

  /// Centre used before any case or position is known (UTM Johor Bahru).
  static const defaultCenter = LatLng(1.5590, 103.6380);

  @override
  State<TacticalMapScreen> createState() => _TacticalMapScreenState();
}

class _TacticalMapScreenState extends State<TacticalMapScreen> {
  late final RoadStatusService _roadService =
      widget.roadService ?? RoadStatusService();
  final MapController _mapController = MapController();

  /// Roads from the database. Null until they load, or when loading fails.
  List<RoadStatus>? _roads;

  // RQF-375 state.
  List<RescueCase> _cases = const [];
  List<Hotspot> _hotspots = const [];
  bool _casesLoaded = false;
  bool _showingSavedCases = false;
  bool _showHotspots = true;
  LatLng? _myPosition;
  String? _locationNote;
  bool _mapReady = false;
  bool _cameraFitted = false;

  StreamSubscription<List<RescueCase>>? _casesSub;
  StreamSubscription<LatLng>? _positionSub;

  @override
  void initState() {
    super.initState();
    _loadRoads();
    _listenToCases();
    _listenToPosition();
  }

  @override
  void dispose() {
    _casesSub?.cancel();
    _positionSub?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadRoads() async {
    try {
      final roads = await _roadService.loadRoads();
      if (mounted) setState(() => _roads = roads);
    } catch (_) {
      // Offline or not allowed yet: keep what is on screen.
    }
  }

  // ---------------------------------------------------------------------
  // RQF-375: cases and hotspots
  // ---------------------------------------------------------------------

  void _listenToCases() {
    final stream = widget.casesStream?.call() ?? CaseService().getCases();
    _casesSub = stream.listen(
      (cases) => _setCases(cases, saved: false),
      onError: (Object _) => _loadSavedCases(),
    );
  }

  Future<void> _loadSavedCases() async {
    // Weak signal: show the cases saved on this phone.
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

  // ---------------------------------------------------------------------
  // RQF-375: my live position
  // ---------------------------------------------------------------------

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

  // ---------------------------------------------------------------------
  // Camera
  // ---------------------------------------------------------------------

  /// Fits the map to the cases and my position the first time they load.
  /// After that the responder moves the map freely.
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

  // ---------------------------------------------------------------------
  // RQF-375: open Case Details from a pin
  // ---------------------------------------------------------------------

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

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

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
        ],
      ),
      floatingActionButton: Column(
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
          const SizedBox(height: 12),
          // RQF-386: download the sector map for no-signal areas.
          FloatingActionButton.extended(
            key: const Key('open_sector_map_pack'),
            heroTag: 'sectorMapPack',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const SectorMapPackScreen(),
              ),
            ),
            icon: const Icon(Icons.download_for_offline),
            label: const Text('Offline Map'),
            backgroundColor: Colors.indigo.shade700,
            foregroundColor: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _map(BuildContext context) {
    final openCases = HotspotService.mappableCases(_cases);
    final roadMarkers = [
      for (final road in _roads ?? const <RoadStatus>[]) road.toBlockedRoad(),
    ];
    // P4 first and P1 last, so the most urgent pins are drawn on top.
    final pinsInDrawOrder = List<RescueCase>.of(openCases)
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
        MarkerLayer(
          markers: [
            // RQF-378: road reports.
            for (final road in roadMarkers)
              Marker(
                key: ValueKey('tactical-road-${road.id}'),
                point: LatLng(road.latitude, road.longitude),
                width: 30,
                height: 30,
                child: GestureDetector(
                  onTap: () => _showRoadDetails(context, road),
                  child: Tooltip(
                    message: 'Road: ${road.roadName}',
                    child: Container(
                      decoration: BoxDecoration(
                        color: OperationalMapColors.roadClosure,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.block,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            // My live position.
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
            // Case pins last so they are drawn on top.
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
  // RQF-378 and RQF-377 (unchanged behaviour)
  // ---------------------------------------------------------------------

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

/// Error shown when the GPS cannot be used.
class _LocationProblem implements Exception {
  const _LocationProblem(this.message);
  final String message;
}

/// A case pin, coloured by priority. Tapping it opens Case Details.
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