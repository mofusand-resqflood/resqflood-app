import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/blocked_road.dart';
import '../models/shelter.dart';

class SafestRouteResult {
  const SafestRouteResult({
    required this.points,
    required this.distanceMeters,
    required this.destination,
    required this.isOfflineFallback,
    required this.avoidedBlockedRoads,
    this.durationSeconds,
    this.hasNearbyBlockedRoad = false,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double? durationSeconds;
  final Shelter destination;
  final bool isOfflineFallback;
  final bool hasNearbyBlockedRoad;
  final List<BlockedRoad> avoidedBlockedRoads;

  double get distanceKm => distanceMeters / 1000.0;

  String get distanceLabel => '${distanceKm.toStringAsFixed(1)} km';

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

class RouteService {
  RouteService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Distance in meters around a verified blocked road considered unsafe.
  static const double blockedRoadRadiusMeters = 150.0;

  /// Requests a driving route to [destination] using OSRM, preferring an
  /// alternative that avoids verified [blockedRoads]. Falls back to a
  /// straight-line route when offline or if the routing API fails.
  Future<SafestRouteResult> getSafestRoute({
    required LatLng origin,
    required Shelter destination,
    List<BlockedRoad> blockedRoads = const [],
  }) async {
    final destLatLng = LatLng(destination.latitude, destination.longitude);

    try {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
            '${origin.longitude},${origin.latitude};'
            '${destLatLng.longitude},${destLatLng.latitude}'
            '?overview=full&geometries=geojson&alternatives=true',
      );

      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final routes = (decoded['routes'] as List<dynamic>? ?? []);

        if (routes.isNotEmpty) {
          final parsed = routes.map((r) {
            final map = r as Map<String, dynamic>;
            final geometry = map['geometry'] as Map<String, dynamic>;
            final coords = geometry['coordinates'] as List<dynamic>;
            final points = coords
                .map((c) {
              final pair = c as List<dynamic>;
              return LatLng(
                (pair[1] as num).toDouble(),
                (pair[0] as num).toDouble(),
              );
            })
                .toList(growable: false);

            final distance = (map['distance'] as num).toDouble();
            final duration = (map['duration'] as num?)?.toDouble();
            final hits = _findBlockedRoadsNearRoute(points, blockedRoads);

            return _CandidateRoute(
              points: points,
              distanceMeters: distance,
              durationSeconds: duration,
              nearbyBlockedRoads: hits,
            );
          }).toList();

          // Prefer routes with zero nearby blocked roads; tie-break by distance.
          parsed.sort((a, b) {
            final hitCompare = a.nearbyBlockedRoads.length.compareTo(
              b.nearbyBlockedRoads.length,
            );
            if (hitCompare != 0) return hitCompare;
            return a.distanceMeters.compareTo(b.distanceMeters);
          });

          final best = parsed.first;
          final allAvoided = <BlockedRoad>[];
          for (final candidate in parsed.skip(1)) {
            for (final road in candidate.nearbyBlockedRoads) {
              if (!best.nearbyBlockedRoads.any((r) => r.id == road.id) &&
                  !allAvoided.any((r) => r.id == road.id)) {
                allAvoided.add(road);
              }
            }
          }

          return SafestRouteResult(
            points: best.points,
            distanceMeters: best.distanceMeters,
            durationSeconds: best.durationSeconds,
            destination: destination,
            isOfflineFallback: false,
            hasNearbyBlockedRoad: best.nearbyBlockedRoads.isNotEmpty,
            avoidedBlockedRoads: allAvoided.isNotEmpty
                ? allAvoided
                : best.nearbyBlockedRoads,
          );
        }
      }
    } catch (_) {
      // Offline, timeout, or API error — fall through to straight-line fallback.
    }

    return buildOfflineFallback(
      origin: origin,
      destination: destination,
      blockedRoads: blockedRoads,
    );
  }

  /// Offline straight-line fallback using Geolocator distance calculation.
  SafestRouteResult buildOfflineFallback({
    required LatLng origin,
    required Shelter destination,
    List<BlockedRoad> blockedRoads = const [],
  }) {
    final destLatLng = LatLng(destination.latitude, destination.longitude);
    final straightMeters = Geolocator.distanceBetween(
      origin.latitude,
      origin.longitude,
      destLatLng.latitude,
      destLatLng.longitude,
    );

    final hits = _findBlockedRoadsNearRoute(
      [origin, destLatLng],
      blockedRoads,
    );

    return SafestRouteResult(
      points: [origin, destLatLng],
      distanceMeters: straightMeters,
      durationSeconds: null,
      destination: destination,
      isOfflineFallback: true,
      hasNearbyBlockedRoad: hits.isNotEmpty,
      avoidedBlockedRoads: hits,
    );
  }

  List<BlockedRoad> _findBlockedRoadsNearRoute(
      List<LatLng> routePoints,
      List<BlockedRoad> blockedRoads,
      ) {
    if (blockedRoads.isEmpty || routePoints.isEmpty) return const [];

    final hits = <BlockedRoad>[];
    for (final road in blockedRoads) {
      final isNear = routePoints.any((pt) {
        final meters = Geolocator.distanceBetween(
          pt.latitude,
          pt.longitude,
          road.latitude,
          road.longitude,
        );
        return meters <= blockedRoadRadiusMeters;
      });
      if (isNear) hits.add(road);
    }
    return hits;
  }

  /// Opens turn-by-turn navigation to [destination] in Google Maps.
  Future<bool> openInGoogleMaps(Shelter destination) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
          '&destination=${destination.latitude},${destination.longitude}'
          '&travelmode=driving',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class _CandidateRoute {
  const _CandidateRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.nearbyBlockedRoads,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double? durationSeconds;
  final List<BlockedRoad> nearbyBlockedRoads;
}
