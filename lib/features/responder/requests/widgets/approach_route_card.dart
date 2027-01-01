// ResQFlood | First Responder | Requests: Route and ETA mini map
//
// RQF-373: shows the route, distance and ETA from my team's current
// position to the victim, on a mini map (flutter_map + OpenStreetMap).
// When the phone is offline (or OSRM fails) it shows a dashed
// straight-line estimate instead, clearly labelled.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../services/osrm_route_service.dart';

/// Returns my current position, or null when it is not available.
typedef ResponderPositionProvider = Future<LatLng?> Function();

class ApproachRouteCard extends StatefulWidget {
  const ApproachRouteCard({
    super.key,
    required this.victimPosition,
    this.victimLabel,
    this.responderPosition,
    this.positionProvider,
    this.routeService,
    this.height = 200,
    this.showTiles = true,
  });

  /// The victim's GPS position from the case.
  final LatLng victimPosition;

  /// Short label for the victim pin, for example the case ref "RQ-1001".
  final String? victimLabel;

  /// Fixed start position. When null, the phone's GPS is used.
  final LatLng? responderPosition;

  /// Replaces the phone GPS lookup (used in tests).
  final ResponderPositionProvider? positionProvider;

  /// Replaces the default OSRM service (used in tests or another server).
  final OsrmRouteService? routeService;

  final double height;

  /// Tests set this to false so no map tiles are downloaded.
  final bool showTiles;

  @override
  State<ApproachRouteCard> createState() => _ApproachRouteCardState();
}

class _ApproachRouteCardState extends State<ApproachRouteCard> {
  late OsrmRouteService _routeService;

  bool _loading = true;
  bool _noPosition = false;
  LatLng? _start;
  ApproachRoute? _route;
  DateTime? _updatedAt;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _routeService = widget.routeService ?? OsrmRouteService();
    _load();
  }

  @override
  void didUpdateWidget(covariant ApproachRouteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.routeService != oldWidget.routeService) {
      _routeService = widget.routeService ?? OsrmRouteService();
    }
    if (widget.victimPosition != oldWidget.victimPosition ||
        widget.responderPosition != oldWidget.responderPosition) {
      _load();
    }
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _noPosition = false;
    });

    final start = widget.responderPosition ?? await _currentPosition();
    if (!mounted || requestId != _requestId) return;

    if (start == null) {
      setState(() {
        _loading = false;
        _noPosition = true;
        _start = null;
        _route = null;
      });
      return;
    }

    final route = await _routeService.getRouteOrEstimate(
      start,
      widget.victimPosition,
    );
    if (!mounted || requestId != _requestId) return;

    setState(() {
      _loading = false;
      _start = start;
      _route = route;
      _updatedAt = DateTime.now();
    });
  }

  Future<LatLng?> _currentPosition() async {
    final provider = widget.positionProvider;
    if (provider != null) {
      try {
        return await provider();
      } catch (_) {
        return null;
      }
    }
    return _deviceGpsPosition();
  }

  /// Reads the phone GPS. Falls back to the last known position.
  static Future<LatLng?> _deviceGpsPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return await _lastKnown();
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          permission == LocationPermission.unableToDetermine) {
        return null;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return LatLng(position.latitude, position.longitude);
    } on TimeoutException {
      return _lastKnown();
    } catch (_) {
      return _lastKnown();
    }
  }

  static Future<LatLng?> _lastKnown() async {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last == null) return null;
      return LatLng(last.latitude, last.longitude);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      key: const Key('approach_route_card'),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.directions),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Route to victim', style: textTheme.titleMedium),
                ),
                IconButton(
                  key: const Key('approach_route_refresh'),
                  tooltip: 'Refresh route',
                  icon: const Icon(Icons.refresh),
                  onPressed: _loading ? null : _load,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: widget.height,
                width: double.infinity,
                child: _map(),
              ),
            ),
            const SizedBox(height: 10),
            _summary(textTheme),
          ],
        ),
      ),
    );
  }

  Widget _map() {
    final victim = widget.victimPosition;
    final start = _start;
    final route = _route;
    final points = <LatLng>[victim, ?start, if (route != null) ...route.points];

    return FlutterMap(
      // New key when the route changes, so the camera fits again.
      key: ValueKey(
        'approach-map-${route?.source}-${route?.points.length}-$start',
      ),
      options: MapOptions(
        initialCenter: victim,
        initialZoom: 15,
        initialCameraFit: points.length > 1
            ? CameraFit.bounds(
                bounds: LatLngBounds.fromPoints(points),
                padding: const EdgeInsets.all(32),
                maxZoom: 17,
              )
            : null,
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
        if (route != null)
          PolylineLayer(
            key: const Key('approach_route_line'),
            polylines: [
              Polyline(
                points: route.points,
                strokeWidth: 4,
                color: route.isEstimate ? Colors.grey.shade700 : Colors.blue,
                pattern: route.isEstimate
                    ? StrokePattern.dashed(segments: const [10, 8])
                    : const StrokePattern.solid(),
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (start != null)
              Marker(
                key: const ValueKey('approach-start-marker'),
                point: start,
                width: 32,
                height: 32,
                child: const _RoundMarker(
                  icon: Icons.local_shipping,
                  color: Colors.blue,
                  tooltip: 'My team (current position)',
                ),
              ),
            Marker(
              key: const ValueKey('approach-victim-marker'),
              point: victim,
              width: 32,
              height: 32,
              child: _RoundMarker(
                icon: Icons.person_pin_circle,
                color: Colors.red,
                tooltip: widget.victimLabel == null
                    ? 'Victim'
                    : 'Victim: ${widget.victimLabel}',
              ),
            ),
          ],
        ),
        const RichAttributionWidget(
          attributions: [TextSourceAttribution('OpenStreetMap contributors')],
        ),
      ],
    );
  }

  Widget _summary(TextTheme textTheme) {
    if (_loading) {
      return const Row(
        key: Key('approach_route_loading'),
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 8),
          Text('Finding route from your position...'),
        ],
      );
    }

    if (_noPosition) {
      return Text(
        'Your location is not available. Turn on GPS and allow location '
        'access, then tap refresh.',
        key: const Key('approach_route_no_position'),
        style: textTheme.bodyMedium?.copyWith(color: Colors.red.shade700),
      );
    }

    final route = _route;
    if (route == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _Stat(
                key: const Key('approach_route_distance'),
                icon: Icons.straighten,
                label: route.isEstimate ? 'Distance (straight)' : 'Distance',
                value: route.distanceLabel,
              ),
            ),
            Expanded(
              child: _Stat(
                key: const Key('approach_route_eta'),
                icon: Icons.schedule,
                label: route.isEstimate ? 'ETA (estimate)' : 'ETA',
                value: route.etaLabel,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (route.isEstimate)
          Text(
            '${_fallbackText(route.fallbackReason)} Showing a straight-line '
            'estimate at ${_routeService.fallbackSpeedKmh.round()} km/h. '
            'Real road distance will be longer.',
            key: const Key('approach_route_estimate_note'),
            style: textTheme.bodySmall?.copyWith(color: Colors.orange.shade900),
          )
        else
          Text(
            'Road route by OSRM. It does not know about flooded or closed '
            'roads, so check road reports before you go.',
            key: const Key('approach_route_osrm_note'),
            style: textTheme.bodySmall,
          ),
        if (_updatedAt != null)
          Text(
            'Updated ${TimeOfDay.fromDateTime(_updatedAt!).format(context)}',
            style: textTheme.bodySmall,
          ),
      ],
    );
  }

  static String _fallbackText(RouteFallbackReason? reason) {
    switch (reason) {
      case RouteFallbackReason.offline:
      case null:
        return 'You are offline.';
      case RouteFallbackReason.timeout:
        return 'Route server did not answer.';
      case RouteFallbackReason.noRoute:
        return 'No road route found.';
      case RouteFallbackReason.serverError:
      case RouteFallbackReason.badResponse:
        return 'Route server error.';
    }
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: textTheme.bodySmall),
              Text(value, style: textTheme.titleMedium),
            ],
          ),
        ),
      ],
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
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}
