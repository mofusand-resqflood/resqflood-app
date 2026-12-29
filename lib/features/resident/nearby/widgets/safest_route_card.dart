import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/last_updated_label.dart';
import '../../../../models/blocked_road.dart';
import '../../../../models/shelter.dart';
import '../../../../services/blocked_road_service.dart';
import '../../../../services/nearby_service.dart';
import '../../../../services/route_service.dart';

class SafestRouteCard extends StatefulWidget {
  const SafestRouteCard({
    super.key,
    this.routeService,
    this.nearbyService,
    this.blockedRoadService,
    this.initialOrigin,
  });

  final RouteService? routeService;
  final NearbyService? nearbyService;
  final BlockedRoadService? blockedRoadService;
  final LatLng? initialOrigin;

  @override
  State<SafestRouteCard> createState() => _SafestRouteCardState();
}

class _SafestRouteCardState extends State<SafestRouteCard> {
  // Default fallback center (Johor Bahru) if GPS is unavailable.
  static const LatLng _fallbackOrigin = LatLng(1.4927, 103.7414);

  late final RouteService _routeService;
  late final NearbyService _nearbyService;
  late final BlockedRoadService _blockedRoadService;

  bool _loading = true;
  String? _error;
  SafestRouteResult? _route;
  LatLng _origin = _fallbackOrigin;
  bool _usingFallbackOrigin = false;
  List<BlockedRoad> _blockedRoads = const [];

  // RQF-450: how old the capacity, roads and ETA on this card are.
  DateTime? _updatedAt;
  bool _usesSavedData = false;

  @override
  void initState() {
    super.initState();
    _routeService = widget.routeService ?? RouteService();
    _nearbyService = widget.nearbyService ?? NearbyService();
    _blockedRoadService = widget.blockedRoadService ?? BlockedRoadService();
    _loadSafestRoute();
  }

  LatLng _fallback() {
    _usingFallbackOrigin = true;
    return _fallbackOrigin;
  }

  Future<LatLng> _resolveOrigin() async {
    _usingFallbackOrigin = false;
    if (widget.initialOrigin != null) return widget.initialOrigin!;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return _fallback();

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return _fallback();
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      ).timeout(const Duration(seconds: 6));

      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return _fallback();
    }
  }

  Future<void> _loadSafestRoute() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final origin = await _resolveOrigin();
      DateTime? updatedAt = DateTime.now();
      var usesSavedData = false;

      List<Shelter> shelters = const [];
      try {
        shelters = await _nearbyService.getOpenShelters().first.timeout(
          const Duration(seconds: 6),
        );
      } catch (_) {
        shelters = await _nearbyService.getCachedShelters();
        updatedAt = await _nearbyService.getCachedSheltersTime();
        usesSavedData = true;
      }

      // RQF-431: never send a resident to a shelter that is full.
      shelters = shelters.where((s) => s.status != 'full').toList();

      if (shelters.isEmpty) {
        if (!mounted) return;
        setState(() {
          _origin = origin;
          _route = null;
          _error = 'No open shelters available to route to.';
          _loading = false;
        });
        return;
      }

      List<BlockedRoad> blockedRoads = const [];
      try {
        blockedRoads = await _blockedRoadService
            .getVerifiedRoads()
            .first
            .timeout(const Duration(seconds: 6));
      } catch (_) {
        // RQF-450: use the saved roads. The card shows the oldest time.
        final saved = await BlockedRoadCache.read();
        blockedRoads = saved?.roads ?? const [];
        usesSavedData = true;
        if (saved == null) {
          updatedAt = null;
        } else if (updatedAt != null && saved.updatedAt.isBefore(updatedAt)) {
          updatedAt = saved.updatedAt;
        }
      }

      // Pick nearest shelter based on straight-line distance from origin.
      final sortedShelters = [...shelters]
        ..sort((a, b) {
          final dA = Geolocator.distanceBetween(
            origin.latitude,
            origin.longitude,
            a.latitude,
            a.longitude,
          );
          final dB = Geolocator.distanceBetween(
            origin.latitude,
            origin.longitude,
            b.latitude,
            b.longitude,
          );
          return dA.compareTo(dB);
        });

      final result = await _routeService.getSafestRoute(
        origin: origin,
        destination: sortedShelters.first,
        blockedRoads: blockedRoads,
      );

      if (!mounted) return;
      setState(() {
        _origin = origin;
        _blockedRoads = blockedRoads;
        _route = result;
        _updatedAt = updatedAt;
        _usesSavedData = usesSavedData;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not compute route: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openNavigation() async {
    final dest = _route?.destination;
    if (dest == null) return;
    final launched = await _routeService.openInGoogleMaps(dest);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.blue.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.alt_route, color: Colors.blue, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Safest Evacuation Route',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh route',
                  onPressed: _loading ? null : _loadSafestRoute,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
          ),

          if (_loading)
            const SizedBox(
              height: 170,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: TextStyle(color: Colors.grey.shade700),
              ),
            )
          else if (_route != null) ...[
            SizedBox(
              height: 190,
              child: FlutterMap(
                options: MapOptions(
                  initialCameraFit: CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints([
                      _origin,
                      LatLng(
                        _route!.destination.latitude,
                        _route!.destination.longitude,
                      ),
                      ..._route!.points,
                    ]),
                    padding: const EdgeInsets.all(28),
                  ),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.resqflood.app',
                  ),
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _route!.points,
                        strokeWidth: 4.5,
                        color: _route!.isOfflineFallback
                            ? Colors.orange
                            : Colors.blue.shade700,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _origin,
                        width: 30,
                        height: 30,
                        child: const Icon(
                          Icons.my_location,
                          color: Colors.blue,
                          size: 24,
                        ),
                      ),
                      Marker(
                        point: LatLng(
                          _route!.destination.latitude,
                          _route!.destination.longitude,
                        ),
                        width: 34,
                        height: 34,
                        child: Icon(
                          Icons.home_work,
                          color: _route!.destination.statusColor,
                          size: 28,
                        ),
                      ),
                      ..._blockedRoads.map(
                        (road) => Marker(
                          point: LatLng(road.latitude, road.longitude),
                          width: 28,
                          height: 28,
                          child: const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.red,
                            size: 24,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'To: ${_route!.destination.name}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _route!.destination.statusLabel,
                    key: const Key('route_shelter_status'),
                    style: TextStyle(
                      color: _route!.destination.statusColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_route!.distanceLabel} · ${_route!.durationLabel}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.grey.shade700,
                    ),
                  ),
                  LastUpdatedLabel(
                    updatedAt: _updatedAt,
                    isOffline: _usesSavedData || _route!.isOfflineFallback,
                    staleAfter: const Duration(minutes: 10),
                  ),
                  const SizedBox(height: 8),
                  if (_usingFallbackOrigin) ...[
                    const _StatusBanner(
                      icon: Icons.location_off,
                      color: Colors.orange,
                      text:
                          'Your location is unavailable, so this route '
                          'starts from a default point. Turn on location '
                          'and refresh.',
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (_route!.isOfflineFallback)
                    _StatusBanner(
                      icon: Icons.wifi_off,
                      color: Colors.orange,
                      text:
                          'Offline fallback: showing straight-line distance. '
                          'Verify road conditions as you travel.',
                    )
                  else if (_route!.hasNearbyBlockedRoad)
                    _StatusBanner(
                      icon: Icons.warning_amber_rounded,
                      color: Colors.red,
                      text:
                          'No fully clear detour found. Route passes near '
                          '${_route!.avoidedBlockedRoads.map((r) => r.roadName).join(', ')}.',
                    )
                  else if (_route!.avoidedBlockedRoads.isNotEmpty)
                    _StatusBanner(
                      icon: Icons.check_circle_outline,
                      color: Colors.green,
                      text:
                          'Avoiding blocked road(s): '
                          '${_route!.avoidedBlockedRoads.map((r) => r.roadName).join(', ')}.',
                    )
                  else
                    const _StatusBanner(
                      icon: Icons.check_circle_outline,
                      color: Colors.green,
                      text: 'No reported blocked roads along this route.',
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _openNavigation,
                      icon: const Icon(Icons.navigation_outlined),
                      label: const Text('Open in Google Maps'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final MaterialColor color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, color: color.shade900),
            ),
          ),
        ],
      ),
    );
  }
}
