// ResQFlood | First Responder / Shelter Manager | Requests / Maps
//
// RQF-373: route and ETA from the responder team to the victim.
//
// Asks an OSRM server (Open Source Routing Machine) for a driving route
// and reads the route line, distance and duration from its JSON answer.
// When the phone is offline, or OSRM fails, it falls back to a
// straight-line (rule-based) estimate so the card always shows something.
//
// No API key is needed. The server address is configurable:
//   flutter run --dart-define=OSRM_BASE_URL=https://your-osrm-server
// Without it, the free public OSRM demo server is used (demo use only,
// about 1 request per second, no uptime promise).
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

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
  static ApproachRoute parseRouteResponse(String body) {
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
    final route = routes.first as Map;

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
    final OsrmHttpResponse response;
    try {
      response = await _httpGet(buildRouteUri(from, to)).timeout(timeout);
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
      return parseRouteResponse(response.body);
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