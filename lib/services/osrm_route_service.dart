// ResQFlood | First Responder / Shelter Manager | Requests / Maps
//
// RQF-373: route and ETA from the responder team to the victim.
//
// Asks an OSRM server (Open Source Routing Machine) for a driving route
// and reads the route line, distance and duration from its JSON answer.
// When the phone is offline, or OSRM fails, it falls back to a
// straight-line (rule-based) estimate so the card always shows something.
//
// RQF-420: compare the original route with a safe alternative route that
// keeps away from flooded or impassable roads (the avoid list). OSRM has no
// "avoid this area" option, so the service (1) asks OSRM for alternative
// routes and (2) forces detours with a via-waypoint beside each blocked
// spot, then keeps only a route that stays outside every avoid area. If no
// safe route is found it falls back to the normal route.
//
// RQF-341: every route has a vehicle profile. A light vehicle also keeps away
// from roads that are closed to light vehicles. A 4WD or lorry may use them,
// and the result then lists them as cautions. OSRM itself only knows cars, so
// the vehicle changes which roads are avoided, not the speed.
//
// No API key is needed. The server address is configurable:
//   flutter run --dart-define=OSRM_BASE_URL=https://your-osrm-server
// Without it, the free public OSRM demo server is used (demo use only,
// about 1 request per second, no uptime promise). The public demo server
// is NOT for production: use your own OSRM server for a real deployment.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/blocked_road.dart';
import '../models/road_status.dart';
import 'connectivity_service.dart';

/// Where a route result came from.
enum RouteSource {
  /// Road route from the OSRM server.
  osrm,

  /// Straight-line estimate (offline or OSRM failed).
  straightLine,
}

/// Why the straight-line estimate was used instead of a road route.
enum RouteFallbackReason { offline, timeout, serverError, noRoute, badResponse }

/// A route (or estimate) from the responder to the victim.
class ApproachRoute {
  const ApproachRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.source,
    this.fallbackReason,
  });

  /// Line to draw on the map, from start to end.
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final RouteSource source;

  /// Only set when [source] is [RouteSource.straightLine].
  final RouteFallbackReason? fallbackReason;

  bool get isEstimate => source == RouteSource.straightLine;

  double get distanceKm => distanceMeters / 1000;

  Duration get eta => Duration(seconds: durationSeconds.round());

  /// "850 m" or "4.2 km".
  String get distanceLabel {
    if (distanceMeters < 1000) return '${distanceMeters.round()} m';
    return '${distanceKm.toStringAsFixed(1)} km';
  }

  /// "under 1 min", "12 min" or "1 h 05 min".
  String get etaLabel {
    final minutes = (durationSeconds / 60).round();
    if (minutes < 1) return 'under 1 min';
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rest = (minutes % 60).toString().padLeft(2, '0');
    return '$hours h $rest min';
  }
}

/// RQF-420: a flooded or impassable spot the safe route must keep away from.
class AvoidArea {
  const AvoidArea({
    required this.center,
    this.radiusMeters = defaultRadiusMeters,
    this.label = '',
    this.flood = const FloodRoadInfo(),
  });

  /// Builds an avoid area from a verified blocked road report.
  factory AvoidArea.fromBlockedRoad(
    BlockedRoad road, {
    double radiusMeters = defaultRadiusMeters,
  }) {
    // RQF-341: a long flooded stretch needs a bigger circle around its
    // middle. The limit keeps parallel roads usable.
    final halfLength = (road.flood.floodedLengthM ?? 0) / 2;
    return AvoidArea(
      center: LatLng(road.latitude, road.longitude),
      radiusMeters: math.max(radiusMeters, math.min(halfLength, 500)),
      label: road.roadName,
      flood: road.flood,
    );
  }

  /// A blocked road is a single map point, so we keep this distance
  /// (in meters) away from it. Big enough to cover the flooded stretch,
  /// small enough not to block parallel roads.
  static const double defaultRadiusMeters = 150;

  final LatLng center;
  final double radiusMeters;

  /// Road name shown on the card, for example "Jalan Skudai".
  final String label;

  /// RQF-341: passability, water depth, trend and detour of the road.
  final FloodRoadInfo flood;

  /// RQF-341: false when the place or the flood status is different, so the
  /// route must be asked again.
  bool sameAs(AvoidArea other) =>
      center == other.center &&
      radiusMeters == other.radiusMeters &&
      mapEquals(flood.toEditableJson(), other.flood.toEditableJson());

  /// RQF-341: true when [vehicle] must keep away. An area without a
  /// passability tier is closed to every vehicle.
  bool blocks(VehicleProfile vehicle) =>
      flood.isReopened ? false : flood.passability?.blocks(vehicle) ?? true;

  /// RQF-341: true when [vehicle] may pass, but only with care.
  bool needsCaution(VehicleProfile vehicle) =>
      !flood.isReopened &&
      !blocks(vehicle) &&
      flood.passability != PassabilityTier.passable;

  /// RQF-341: for example "4WD Only · Knee (40 cm) · Rising".
  String get cautionLabel => [
    if (flood.passability == PassabilityTier.closedLight) '4WD Only',
    if (flood.passability == PassabilityTier.oneLane) 'One Lane Flooded',
    ?flood.depthLabel,
    ?flood.trend?.label,
  ].join(' · ');

  /// RQF-341: detour text with its origin, or null.
  String? get detourLabel {
    final detour = flood.detourNote;
    if (detour == null) return null;
    return flood.source == RoadSourceType.officialJkr
        ? 'Official detour: $detour'
        : 'Detour: $detour';
  }

  /// True when any part of [line] comes within [radiusMeters] of [center].
  bool touches(List<LatLng> line) {
    if (line.isEmpty) return false;
    if (line.length == 1) {
      return const Distance().as(LengthUnit.Meter, center, line.first) <=
          radiusMeters;
    }
    for (var i = 0; i < line.length - 1; i++) {
      if (distanceToSegmentMeters(center, line[i], line[i + 1]) <=
          radiusMeters) {
        return true;
      }
    }
    return false;
  }

  /// Shortest distance from [p] to the line segment [a]-[b], in meters.
  static double distanceToSegmentMeters(LatLng p, LatLng a, LatLng b) {
    final c = closestPointOnSegment(p, a, b);
    return _flatMeters(p, c);
  }

  /// Point on the segment [a]-[b] that is closest to [p].
  /// Uses a flat (local) projection, which is accurate for city distances.
  static LatLng closestPointOnSegment(LatLng p, LatLng a, LatLng b) {
    final cosLat = math.cos(p.latitude * math.pi / 180);
    final ax = a.longitude * cosLat, ay = a.latitude;
    final bx = b.longitude * cosLat, by = b.latitude;
    final px = p.longitude * cosLat, py = p.latitude;
    final dx = bx - ax, dy = by - ay;
    final lengthSquared = dx * dx + dy * dy;
    var t = 0.0;
    if (lengthSquared > 0) {
      t = (((px - ax) * dx + (py - ay) * dy) / lengthSquared).clamp(0.0, 1.0);
    }
    return LatLng(
      a.latitude + t * (b.latitude - a.latitude),
      a.longitude + t * (b.longitude - a.longitude),
    );
  }

  static double _flatMeters(LatLng p, LatLng q) {
    const metersPerDegree = 111320.0;
    final cosLat = math.cos(p.latitude * math.pi / 180);
    final x = (q.longitude - p.longitude) * metersPerDegree * cosLat;
    final y = (q.latitude - p.latitude) * metersPerDegree;
    return math.sqrt(x * x + y * y);
  }
}

/// RQF-420: how the safe route was chosen.
enum SafeRouteStatus {
  /// The original route does not touch any avoid area, so it is also safe.
  originalIsSafe,

  /// A different road route was found that avoids every avoid area.
  alternativeFound,

  /// No safe road route was found (or OSRM failed). The normal route is
  /// shown instead, with a warning.
  fallback,
}

/// RQF-420: the original route and the safe alternative, side by side.
class RouteComparison {
  const RouteComparison({
    required this.original,
    required this.safe,
    required this.status,
    required this.safeLabel,
    this.blockedOnOriginal = const [],
    this.cautions = const [],
    this.vehicle = VehicleProfile.light,
  });

  /// Normal fastest route (OSRM) or straight-line estimate.
  final ApproachRoute original;

  /// Route to use. Same as [original] when [status] is not
  /// [SafeRouteStatus.alternativeFound].
  final ApproachRoute safe;

  final SafeRouteStatus status;

  /// Name for the safe route, for example "North Bypass".
  final String safeLabel;

  /// Avoid areas the original route passes through.
  final List<AvoidArea> blockedOnOriginal;

  /// RQF-341: flooded roads on [safe] that [vehicle] may use with care.
  final List<AvoidArea> cautions;
  final VehicleProfile vehicle;

  bool get isFallback => status == SafeRouteStatus.fallback;

  /// Extra distance of the safe route compared with the original.
  double get extraMeters => safe.distanceMeters - original.distanceMeters;

  /// Extra time of the safe route compared with the original.
  double get extraSeconds => safe.durationSeconds - original.durationSeconds;
}

/// Thrown when OSRM does not give a usable route.
class OsrmRouteException implements Exception {
  const OsrmRouteException(this.reason, this.message);

  final RouteFallbackReason reason;
  final String message;

  @override
  String toString() => 'OsrmRouteException($reason): $message';
}

/// Sends a GET request and returns the status code and body.
/// Replaced in tests so no real network call is made.
typedef OsrmHttpGet = Future<OsrmHttpResponse> Function(Uri uri);

class OsrmHttpResponse {
  const OsrmHttpResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

class OsrmRouteService {
  OsrmRouteService({
    String? baseUrl,
    OsrmHttpGet? httpGet,
    Future<bool> Function()? isOnline,
    this.timeout = const Duration(seconds: 10),
    this.fallbackSpeedKmh = defaultFallbackSpeedKmh,
  }) : baseUrl = _trimSlash(baseUrl ?? configuredBaseUrl),
       _httpGet = httpGet ?? _defaultHttpGet,
       _isOnline = isOnline ?? ConnectivityService().checkConnection;

  /// Set with --dart-define=OSRM_BASE_URL=... (no key needed).
  static const String configuredBaseUrl = String.fromEnvironment(
    'OSRM_BASE_URL',
    defaultValue: 'https://router.project-osrm.org',
  );

  /// OSRM profile. The public demo server only supports "driving".
  static const String profile = 'driving';

  /// Average speed for the straight-line estimate (flooded roads, slow).
  static const double defaultFallbackSpeedKmh = 25;

  final String baseUrl;
  final Duration timeout;
  final double fallbackSpeedKmh;
  final OsrmHttpGet _httpGet;
  final Future<bool> Function() _isOnline;

  /// Builds the OSRM route request URL.
  /// OSRM wants "longitude,latitude" (longitude first).
  Uri buildRouteUri(LatLng from, LatLng to) {
    final coords =
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
    return Uri.parse('$baseUrl/route/v1/$profile/$coords').replace(
      queryParameters: const {
        'overview': 'full',
        'geometries': 'geojson',
        'alternatives': 'false',
        'steps': 'false',
      },
    );
  }

  /// Reads the first route from an OSRM JSON answer.
  /// Throws [OsrmRouteException] when there is no usable route.
  static ApproachRoute parseRouteResponse(String body) =>
      parseAllRoutesResponse(body).first;

  /// RQF-420: reads every route from an OSRM JSON answer (the first route
  /// plus any alternatives). The first route must be valid, otherwise
  /// [OsrmRouteException] is thrown. Broken alternatives are skipped.
  static List<ApproachRoute> parseAllRoutesResponse(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const OsrmRouteException(
        RouteFallbackReason.badResponse,
        'Response is not JSON',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const OsrmRouteException(
        RouteFallbackReason.badResponse,
        'Response is not a JSON object',
      );
    }

    final code = decoded['code']?.toString();
    if (code != 'Ok') {
      final reason = (code == 'NoRoute' || code == 'NoSegment')
          ? RouteFallbackReason.noRoute
          : RouteFallbackReason.serverError;
      throw OsrmRouteException(
        reason,
        'OSRM code $code: ${decoded['message'] ?? ''}',
      );
    }

    final routes = decoded['routes'];
    if (routes is! List || routes.isEmpty || routes.first is! Map) {
      throw const OsrmRouteException(
        RouteFallbackReason.noRoute,
        'No routes in response',
      );
    }

    final result = <ApproachRoute>[_parseOneRoute(routes.first as Map)];
    for (final extra in routes.skip(1)) {
      if (extra is! Map) continue;
      try {
        result.add(_parseOneRoute(extra));
      } on OsrmRouteException {
        // Skip a broken alternative; the first route is still usable.
      }
    }
    return result;
  }

  static ApproachRoute _parseOneRoute(Map route) {
    final distance = route['distance'];
    final duration = route['duration'];
    if (distance is! num || duration is! num) {
      throw const OsrmRouteException(
        RouteFallbackReason.badResponse,
        'Route has no distance or duration',
      );
    }

    final points = <LatLng>[];
    final geometry = route['geometry'];
    if (geometry is Map && geometry['coordinates'] is List) {
      for (final c in geometry['coordinates'] as List) {
        if (c is List && c.length >= 2 && c[0] is num && c[1] is num) {
          // GeoJSON order is [longitude, latitude].
          points.add(
            LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
          );
        }
      }
    }
    if (points.length < 2) {
      throw const OsrmRouteException(
        RouteFallbackReason.badResponse,
        'Route line has fewer than 2 points',
      );
    }

    return ApproachRoute(
      points: points,
      distanceMeters: distance.toDouble(),
      durationSeconds: duration.toDouble(),
      source: RouteSource.osrm,
    );
  }

  /// Asks OSRM for a road route. Throws [OsrmRouteException] on failure.
  Future<ApproachRoute> fetchRoute(LatLng from, LatLng to) async {
    final routes = await _fetchRoutes(buildRouteUri(from, to));
    return routes.first;
  }

  /// RQF-420: builds a route URL through several points in order
  /// (start, optional via-waypoints, end). [alternatives] only works with
  /// exactly 2 points; OSRM ignores it otherwise, so it is sent only then.
  Uri buildRouteUriThrough(
    List<LatLng> waypoints, {
    bool alternatives = false,
  }) {
    final coords = waypoints
        .map((p) => '${p.longitude},${p.latitude}')
        .join(';');
    final useAlternatives = alternatives && waypoints.length == 2;
    return Uri.parse('$baseUrl/route/v1/$profile/$coords').replace(
      queryParameters: {
        'overview': 'full',
        'geometries': 'geojson',
        'alternatives': useAlternatives ? 'true' : 'false',
        'steps': 'false',
      },
    );
  }

  /// RQF-420: asks OSRM for routes through [waypoints]. Returns the main
  /// route first, then any alternatives. Throws [OsrmRouteException].
  Future<List<ApproachRoute>> fetchRoutesThrough(
    List<LatLng> waypoints, {
    bool alternatives = false,
  }) {
    return _fetchRoutes(
      buildRouteUriThrough(waypoints, alternatives: alternatives),
    );
  }

  Future<List<ApproachRoute>> _fetchRoutes(Uri uri) async {
    final OsrmHttpResponse response;
    try {
      response = await _httpGet(uri).timeout(timeout);
    } on TimeoutException {
      throw const OsrmRouteException(
        RouteFallbackReason.timeout,
        'OSRM did not answer in time',
      );
    } on http.ClientException catch (e) {
      // No network, DNS failure or connection refused.
      throw OsrmRouteException(RouteFallbackReason.offline, e.message);
    }

    // OSRM sends 400 with a JSON "code" (for example NoRoute),
    // so try to read the body before treating it as a server error.
    if (response.statusCode == 200 || response.statusCode == 400) {
      return parseAllRoutesResponse(response.body);
    }
    throw OsrmRouteException(
      RouteFallbackReason.serverError,
      'HTTP ${response.statusCode}',
    );
  }

  /// Straight-line (as the crow flies) estimate. Works fully offline.
  ApproachRoute straightLineEstimate(
    LatLng from,
    LatLng to, {
    RouteFallbackReason reason = RouteFallbackReason.offline,
  }) {
    final meters = const Distance().as(LengthUnit.Meter, from, to);
    final metersPerSecond = fallbackSpeedKmh * 1000 / 3600;
    return ApproachRoute(
      points: [from, to],
      distanceMeters: meters,
      durationSeconds: metersPerSecond > 0 ? meters / metersPerSecond : 0,
      source: RouteSource.straightLine,
      fallbackReason: reason,
    );
  }

  /// Road route when online; straight-line estimate when offline or
  /// when OSRM fails. Never throws.
  Future<ApproachRoute> getRouteOrEstimate(LatLng from, LatLng to) async {
    bool online;
    try {
      online = await _isOnline();
    } catch (_) {
      online = true; // Unknown: try OSRM, the timeout protects us.
    }
    if (!online) {
      return straightLineEstimate(from, to);
    }

    try {
      return await fetchRoute(from, to);
    } on OsrmRouteException catch (e) {
      return straightLineEstimate(from, to, reason: e.reason);
    } catch (_) {
      return straightLineEstimate(
        from,
        to,
        reason: RouteFallbackReason.serverError,
      );
    }
  }

  /// True when the app is using the free public OSRM demo server.
  /// The card shows a "not for production" note in that case.
  bool get isDemoServer => baseUrl.contains('router.project-osrm.org');

  /// RQF-420: how far beside a blocked spot the detour waypoint is placed,
  /// added to the avoid radius. Tried nearest first.
  static const List<double> detourOffsetsMeters = [500, 1500];

  /// RQF-420: original route plus a safe alternative that avoids every
  /// area in [avoid] that is closed to [vehicle]. Never throws.
  ///
  /// Steps:
  /// 1. Get the normal route (or the straight-line estimate if offline).
  /// 2. If it does not touch any avoid area, it is already safe.
  /// 3. Ask OSRM for alternative routes and keep the first safe one.
  /// 4. Otherwise force a detour: add a via-waypoint beside each blocked
  ///    spot (left side, then right side, near then far) and keep the
  ///    shortest safe route.
  /// 5. If nothing works, fall back to the normal route.
  Future<RouteComparison> compareRoutes(
    LatLng from,
    LatLng to, {
    List<AvoidArea> avoid = const [],
    VehicleProfile vehicle = VehicleProfile.light,
  }) async {
    final original = await getRouteOrEstimate(from, to);
    final closed = avoid.where((a) => a.blocks(vehicle)).toList();
    final hits = closed.where((a) => a.touches(original.points)).toList();
    List<AvoidArea> cautionsOn(ApproachRoute r) => [
      for (final a in avoid)
        if (a.needsCaution(vehicle) && a.touches(r.points)) a,
    ];

    if (hits.isEmpty) {
      return RouteComparison(
        original: original,
        safe: original,
        status: SafeRouteStatus.originalIsSafe,
        safeLabel: 'Original route (clear)',
        cautions: cautionsOn(original),
        vehicle: vehicle,
      );
    }

    RouteComparison fallback() => RouteComparison(
      original: original,
      safe: original,
      status: SafeRouteStatus.fallback,
      safeLabel: 'Normal route (fallback)',
      blockedOnOriginal: hits,
      cautions: cautionsOn(original),
      vehicle: vehicle,
    );

    // A straight-line estimate means OSRM is unreachable: no detour possible.
    if (original.isEstimate) return fallback();

    bool isSafe(ApproachRoute r) => !closed.any((a) => a.touches(r.points));

    RouteComparison found(ApproachRoute safe) => RouteComparison(
      original: original,
      safe: safe,
      status: SafeRouteStatus.alternativeFound,
      safeLabel: bypassLabel(original.points, safe.points),
      blockedOnOriginal: hits,
      cautions: cautionsOn(safe),
      vehicle: vehicle,
    );

    // Step 3: OSRM's own alternative routes.
    try {
      final routes = await fetchRoutesThrough([from, to], alternatives: true);
      for (final r in routes) {
        if (isSafe(r)) return found(r);
      }
    } on OsrmRouteException {
      // Try the detour waypoints next.
    } catch (_) {}

    // Step 4: forced detours with via-waypoints beside each blocked spot.
    final ordered = [...hits]
      ..sort(
        (a, b) => const Distance()
            .as(LengthUnit.Meter, from, a.center)
            .compareTo(const Distance().as(LengthUnit.Meter, from, b.center)),
      );
    final travelBearing = const Distance().bearing(from, to);

    for (final offset in detourOffsetsMeters) {
      ApproachRoute? best;
      for (final side in const [-90.0, 90.0]) {
        final vias = [
          for (final area in ordered)
            const Distance().offset(
              area.center,
              area.radiusMeters + offset,
              travelBearing + side,
            ),
        ];
        try {
          final routes = await fetchRoutesThrough([from, ...vias, to]);
          final r = routes.first;
          if (isSafe(r) &&
              (best == null || r.durationSeconds < best.durationSeconds)) {
            best = r;
          }
        } on OsrmRouteException {
          // This side has no usable road; try the other side.
        } catch (_) {}
      }
      if (best != null) return found(best);
    }

    // Step 5: avoidance failed, show the normal route.
    return fallback();
  }

  /// RQF-420: names a bypass by the direction it leaves the original
  /// route, for example "North Bypass". Finds the point of [safeLine] that
  /// is farthest from [originalLine] and checks which direction it is in.
  static String bypassLabel(List<LatLng> originalLine, List<LatLng> safeLine) {
    if (originalLine.isEmpty || safeLine.isEmpty) return 'Safe route';
    LatLng? from;
    LatLng? to;
    var farthest = -1.0;
    for (final p in safeLine) {
      var closest = originalLine.first;
      var closestMeters = double.infinity;
      final segments = originalLine.length == 1 ? 1 : originalLine.length - 1;
      for (var i = 0; i < segments; i++) {
        final a = originalLine[i];
        final b = originalLine.length == 1 ? a : originalLine[i + 1];
        final c = AvoidArea.closestPointOnSegment(p, a, b);
        final m = const Distance().as(LengthUnit.Meter, p, c);
        if (m < closestMeters) {
          closestMeters = m;
          closest = c;
        }
      }
      if (closestMeters > farthest) {
        farthest = closestMeters;
        from = closest;
        to = p;
      }
    }
    if (from == null || to == null || farthest < 1) return 'Safe route';
    final bearing = (const Distance().bearing(from, to) + 360) % 360;
    if (bearing >= 315 || bearing < 45) return 'North Bypass';
    if (bearing < 135) return 'East Bypass';
    if (bearing < 225) return 'South Bypass';
    return 'West Bypass';
  }

  static String _trimSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  // Uses package:http, so it works on Android, iOS and Chrome (web).
  static Future<OsrmHttpResponse> _defaultHttpGet(Uri uri) async {
    final response = await http.get(
      uri,
      headers: const {'Accept': 'application/json'},
    );
    return OsrmHttpResponse(response.statusCode, response.body);
  }
}
