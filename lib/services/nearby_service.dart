import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shelter.dart';
import 'session_work.dart';

class NearbyService {
  static const _cacheKey = 'cached_open_shelters';

  /// RQF-450: when the saved list came from the server. Keys that start with
  /// "resident_last_" are deleted at sign-out.
  static const _cacheTimeKey = 'resident_last_shelters_at';

  Future<Position?> _getCurrentLocation() async {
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
    final latitude = position?.latitude ?? 3.0738;
    final longitude = position?.longitude ?? 101.5183;

    final shelters = rows.map((raw) {
      final json = Map<String, dynamic>.from(raw as Map);
      final base = Shelter.fromJson(json);

      return Shelter.fromJson(
        json,
        distance: Geolocator.distanceBetween(
          latitude,
          longitude,
          base.latitude,
          base.longitude,
        ),
      );
    }).toList();

    shelters.sort(
      (a, b) => (a.distance ?? 0).compareTo(b.distance ?? 0),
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
              await preferences.setString(
                _cacheTimeKey,
                DateTime.now().toUtc().toIso8601String(),
              );
            });
          } catch (_) {
            // Live data remains usable if caching fails.
          }

          return SessionWork.allows(generation)
              ? shelters
              : <Shelter>[];
        });
  }

  /// RQF-450: the time of [getCachedShelters], or null when it is not known.
  Future<DateTime?> getCachedSheltersTime() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return DateTime.tryParse(preferences.getString(_cacheTimeKey) ?? '');
    } catch (_) {
      return null;
    }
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
