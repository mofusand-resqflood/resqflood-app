// ResQFlood | Resident | Nearby
//
// RQF-325: safest route from the resident to a shelter.
//
// Routing approach: OSRM (Open Source Routing Machine), through the shared
// OsrmRouteService. OSRM has no "avoid this area" option, so verified
// blocked roads are turned into avoid areas and OsrmRouteService (1) asks
// for alternative routes and (2) forces a detour with a via-waypoint beside
// each blocked road, keeping only a route that stays outside every avoid
// area. When the phone is offline, or OSRM fails, a straight-line distance
// is shown instead, so the card always has something to show.
//
// No API key is needed. Set your own server with
//   flutter run --dart-define=OSRM_BASE_URL=https://your-osrm-server
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/blocked_road.dart';
import '../models/road_status.dart';
import '../models/shelter.dart';
import 'osrm_route_service.dart';

class SafestRouteResult {
  const SafestRouteResult({
    required this.points,
    required this.distanceMeters,
    required this.destination,
    required this.isOfflineFallback,
    required this.avoidedBlockedRoads,
    this.durationSeconds,
    this.hasNearbyBlockedRoad = false,
    this.cautionRoads = const [],
    this.vehicle = VehicleProfile.light,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double? durationSeconds;
  final Shelter destination;

  /// True when only a straight-line distance is shown (offline or OSRM failed).
  final bool isOfflineFallback;

  /// True when the shown route still passes a verified blocked road.
  final bool hasNearbyBlockedRoad;

  /// Blocked roads the route avoids. When [hasNearbyBlockedRoad] is true,
  /// these are the blocked roads the route still passes.
  final List<BlockedRoad> avoidedBlockedRoads;

  /// RQF-341: flooded roads on the route that [vehicle] may use with care.
  final List<BlockedRoad> cautionRoads;
  final VehicleProfile vehicle;

  /// RQF-341: roads on this route that are closed to light vehicles only, so
  /// a 4WD could still pass.
  List<BlockedRoad> get saferVehicleRoads => [
    if (hasNearbyBlockedRoad)
      for (final road in avoidedBlockedRoads)
        if (road.flood.passability == PassabilityTier.closedLight) road,
  ];

  double get distanceKm => distanceMeters / 1000.0;

  String get distanceLabel => distanceMeters < 1000
      ? '${distanceMeters.round()} m'
      : '${distanceKm.toStringAsFixed(1)} km';

  String get durationLabel {
    if (durationSeconds == null) return 'ETA unavailable offline';
    final minutes = (durationSeconds! / 60).round();
    if (minutes < 1) return '< 1 min';
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    return rem == 0 ? '${hours}h' : '${hours}h ${rem}m';
  }
}

/// Opens a link outside the app. Replaced in tests.
typedef RouteUrlLauncher = Future<bool> Function(Uri uri);

class RouteService {
  RouteService({OsrmRouteService? osrm, RouteUrlLauncher? launcher})
    : _osrm = osrm ?? OsrmRouteService(),
      _launcher =
          launcher ??
          ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  final OsrmRouteService _osrm;
  final RouteUrlLauncher _launcher;

  /// Distance in meters around a verified blocked road the route must keep.
  static const double blockedRoadRadiusMeters = AvoidArea.defaultRadiusMeters;

  /// Route to [destination] that avoids the verified [blockedRoads] that are
  /// closed to [vehicle].
  /// Falls back to a straight-line distance when offline. Never throws.
  Future<SafestRouteResult> getSafestRoute({
    required LatLng origin,
    required Shelter destination,
    List<BlockedRoad> blockedRoads = const [],
    VehicleProfile vehicle = VehicleProfile.light,
  }) async {
    final destLatLng = LatLng(destination.latitude, destination.longitude);
    final avoid = [
      for (final road in blockedRoads) AvoidArea.fromBlockedRoad(road),
    ];

    final comparison = await _osrm.compareRoutes(
      origin,
      destLatLng,
      avoid: avoid,
      vehicle: vehicle,
    );

    final route = comparison.safe;
    final stillBlocked = route.isEstimate
        ? _roadsNear(route.points, blockedRoads, vehicle)
        : comparison.status == SafeRouteStatus.fallback
        ? comparison.blockedOnOriginal
              .map((a) => _roadFor(a, blockedRoads))
              .whereType<BlockedRoad>()
              .toList()
        : const <BlockedRoad>[];

    final avoided = comparison.status == SafeRouteStatus.alternativeFound
        ? comparison.blockedOnOriginal
              .map((a) => _roadFor(a, blockedRoads))
              .whereType<BlockedRoad>()
              .toList()
        : const <BlockedRoad>[];

    return SafestRouteResult(
      points: route.points,
      distanceMeters: route.distanceMeters,
      durationSeconds: route.isEstimate ? null : route.durationSeconds,
      destination: destination,
      isOfflineFallback: route.isEstimate,
      hasNearbyBlockedRoad: stillBlocked.isNotEmpty,
      avoidedBlockedRoads: stillBlocked.isNotEmpty ? stillBlocked : avoided,
      cautionRoads: comparison.cautions
          .map((a) => _roadFor(a, blockedRoads))
          .whereType<BlockedRoad>()
          .toList(),
      vehicle: vehicle,
    );
  }

  /// Blocked roads within the avoid radius of [line]. Used for the
  /// straight-line fallback, where no detour is possible.
  List<BlockedRoad> _roadsNear(
    List<LatLng> line,
    List<BlockedRoad> blockedRoads,
    VehicleProfile vehicle,
  ) {
    return [
      for (final road in blockedRoads)
        if (road.blocks(vehicle) &&
            AvoidArea.fromBlockedRoad(road).touches(line))
          road,
    ];
  }

  BlockedRoad? _roadFor(AvoidArea area, List<BlockedRoad> roads) {
    for (final road in roads) {
      if (road.latitude == area.center.latitude &&
          road.longitude == area.center.longitude) {
        return road;
      }
    }
    return null;
  }

  /// Link that opens turn-by-turn driving navigation in Google Maps.
  Uri googleMapsUri(Shelter destination) => Uri.parse(
    'https://www.google.com/maps/dir/?api=1'
    '&destination=${destination.latitude},${destination.longitude}'
    '&travelmode=driving',
  );

  /// Opens turn-by-turn navigation to [destination] in Google Maps.
  Future<bool> openInGoogleMaps(Shelter destination) async {
    try {
      return await _launcher(googleMapsUri(destination));
    } catch (_) {
      return false;
    }
  }
}
