// ResQFlood | First Responder | Maps
//
// RQF-375: Hotspots Detected. A hotspot is a group of 3 or more open cases
// that are all within 300 m of the hotspot centre.
//
// How the grouping works (rule-based, no AI, works offline):
// 1. Only open cases with GPS are used (resolved cases and cases without
//    GPS are skipped).
// 2. For every case, count the other free cases within 300 m.
// 3. The case with the most neighbours becomes a hotspot centre. It and
//    every free case within 300 m of it form one hotspot.
// 4. Those cases are taken out, and steps 2 and 3 repeat until no case has
//    at least 2 free neighbours left.
// A case is never counted in two hotspots, and the result is the same every
// time for the same cases.
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/rescue_case.dart';

/// One detected hotspot: 3 or more open cases within [radiusMeters].
class Hotspot {
  const Hotspot({
    required this.id,
    required this.center,
    required this.cases,
    required this.radiusMeters,
  });

  /// Stable id, made from the centre case id.
  final String id;

  /// Location of the centre case. Every case in [cases] is within
  /// [radiusMeters] of this point.
  final LatLng center;

  /// Cases in this hotspot, highest priority first.
  final List<RescueCase> cases;

  final double radiusMeters;

  int get count => cases.length;

  /// Highest priority in the hotspot (P1 is the highest).
  String get topPriority => cases.first.priority;
}

class HotspotService {
  const HotspotService({
    this.radiusMeters = defaultRadiusMeters,
    this.minCases = defaultMinCases,
  });

  /// The story rule: 3 or more cases within 300 m.
  static const double defaultRadiusMeters = 300;
  static const int defaultMinCases = 3;

  final double radiusMeters;
  final int minCases;

  /// Cases that can be on the map: has GPS and is not resolved.
  static List<RescueCase> mappableCases(List<RescueCase> cases) => cases
      .where(
        (c) =>
            c.latitude != null && c.longitude != null && c.status != 'resolved',
      )
      .toList();

  /// Finds the hotspots in [cases]. Biggest hotspot first.
  List<Hotspot> detect(List<RescueCase> cases) {
    final open = mappableCases(cases);
    if (open.length < minCases) return const [];

    // Neighbours of each case (index lists), worked out once.
    final neighbours = List<List<int>>.generate(open.length, (_) => <int>[]);
    for (var i = 0; i < open.length; i++) {
      for (var j = i + 1; j < open.length; j++) {
        final d = distanceMeters(
          open[i].latitude!,
          open[i].longitude!,
          open[j].latitude!,
          open[j].longitude!,
        );
        if (d <= radiusMeters) {
          neighbours[i].add(j);
          neighbours[j].add(i);
        }
      }
    }

    final used = List<bool>.filled(open.length, false);
    final hotspots = <Hotspot>[];

    while (true) {
      var seed = -1;
      var seedFree = 0;
      for (var i = 0; i < open.length; i++) {
        if (used[i]) continue;
        final free = neighbours[i].where((n) => !used[n]).length;
        if (seed == -1 ||
            free > seedFree ||
            (free == seedFree && _isBetterSeed(open[i], open[seed]))) {
          seed = i;
          seedFree = free;
        }
      }

      // Not enough cases close together any more.
      if (seed == -1 || seedFree + 1 < minCases) break;

      final members = <RescueCase>[open[seed]];
      used[seed] = true;
      for (final n in neighbours[seed]) {
        if (!used[n]) {
          members.add(open[n]);
          used[n] = true;
        }
      }

      final centre = open[seed];
      hotspots.add(
        Hotspot(
          id: 'hotspot-${centre.id}',
          center: LatLng(centre.latitude!, centre.longitude!),
          cases: _byPriority(members),
          radiusMeters: radiusMeters,
        ),
      );
    }

    return hotspots;
  }

  /// When two cases have the same number of neighbours, the higher priority
  /// one is the centre. Then the smaller id, so the result never changes.
  static bool _isBetterSeed(RescueCase a, RescueCase b) {
    final byPriority = a.priority.compareTo(b.priority);
    if (byPriority != 0) return byPriority < 0;
    return a.id.compareTo(b.id) < 0;
  }

  static List<RescueCase> _byPriority(List<RescueCase> cases) {
    final sorted = List<RescueCase>.of(cases);
    sorted.sort((a, b) {
      final byPriority = a.priority.compareTo(b.priority);
      if (byPriority != 0) return byPriority;
      return a.id.compareTo(b.id);
    });
    return sorted;
  }

  /// Distance in metres between two GPS points (haversine formula).
  static double distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadius = 6371000.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return earthRadius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _rad(double degrees) => degrees * math.pi / 180;
}
