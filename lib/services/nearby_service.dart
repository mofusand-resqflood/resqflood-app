import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shelter.dart';
import 'session_work.dart';

class NearbyService {
  static const _cacheKey = 'cached_open_shelters';

  /// Tests give a position here. In the app the phone's GPS is read.
  NearbyService({Future<Position?> Function()? positionReader})
      : _positionReader = positionReader;

  final Future<Position?> Function()? _positionReader;

  Future<Position?> _getCurrentLocation() async {
    final reader = _positionReader;
    if (reader != null) return reader();

    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return null;
      }

      return await Geolocator.getCurrentPosition();
    } catch (_) {
      return null;
    }
  }

  List<Shelter> _sorted(
    List<dynamic> rows,
    Position? position,
  ) {
    final shelters = rows.map((raw) {
      final json = Map<String, dynamic>.from(raw as Map);
      final base = Shelter.fromJson(json);

      // No position means no distance. A made-up one would mislead.
      if (position == null) return base;

      return Shelter.fromJson(
        json,
        distance: Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          base.latitude,
          base.longitude,
        ),
      );
    }).toList();

    shelters.sort(
      (a, b) => position == null
          ? a.name.compareTo(b.name)
          : a.distance!.compareTo(b.distance!),
    );

    return shelters;
  }

  /// RQF-431: every shelter that is not closed, so Nearly Full and Full
  /// shelters stay on the list with their status.
  Stream<List<Shelter>> getOpenShelters() async* {
    final generation = SessionWork.generation;
    final position = await _getCurrentLocation();

    if (!SessionWork.allows(generation)) return;

    yield* Supabase.instance.client
        .from('shelters')
        .stream(primaryKey: ['id'])
        .inFilter('status', ['open', 'nearly_full', 'full'])
        .asyncMap((rows) async {
          if (!SessionWork.allows(generation)) {
            return <Shelter>[];
          }

          final shelters = _sorted(rows, position);

          try {
            await SessionWork.write(generation, () async {
              final preferences =
                  await SharedPreferences.getInstance();

              final encoded = jsonEncode(
                shelters.map((shelter) => shelter.toJson()).toList(),
              );

              if (!await preferences.setString(_cacheKey, encoded)) {
                throw StateError('Shelter cache write failed.');
              }
            });
          } catch (_) {
            // Live data remains usable if caching fails.
          }

          return SessionWork.allows(generation)
              ? shelters
              : <Shelter>[];
        });
  }

  Future<List<Shelter>> getCachedShelters() async {
    final generation = SessionWork.generation;

    try {
      final preferences = await SharedPreferences.getInstance();
      if (!SessionWork.allows(generation)) return [];

      final raw = preferences.getString(_cacheKey);
      if (raw == null) return [];

      final rows = jsonDecode(raw);
      if (rows is! List) return [];

      final position = await _getCurrentLocation();

      return SessionWork.allows(generation)
          ? _sorted(rows, position)
          : [];
    } catch (_) {
      return [];
    }
  }
}
