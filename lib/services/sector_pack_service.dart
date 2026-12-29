// ResQFlood | First Responder | Offline
//
// RQF-386: download my sector's offline map.
//
// A sector pack holds, for the area around the responder's station:
//  * map tiles for zoom 10 to 15 (tiles/{z}/{x}/{y}.png)
//  * the shelters in the area (shelters.json)
//  * the road status reports in the area (roads.json)
//  * a manifest with the station, area, counts and download time
//
// The pack is written to a temporary folder first and only replaces the
// old pack when everything is saved, so a failed or cancelled download
// never leaves a half pack behind.
//
// Map tiles come from Stadia Maps, whose terms allow offline caching in a
// mobile app (tile.openstreetmap.org does not):
//  * https://stadiamaps.com/terms-of-service
//  * at most 100 MB of map tiles cached on one device
//  * tiles older than the server's cache time (7 days when none is sent) are
//    downloaded again on the next update. Offline, the saved map still opens.
//  * the map shows "© Stadia Maps © OpenMapTiles © OpenStreetMap"
//  * tiles are downloaded 2 at a time with the app's own User-Agent
//  * the free plan is for non-commercial or evaluation use only
// The API key is NOT in the code. Pass it at run or build time:
//   --dart-define=STADIA_API_KEY=your_key

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/road_status.dart';
import '../models/shelter.dart';
import 'sector_pack_store.dart';

/// The responder's station, read from the server.
class SectorStation {
  const SectorStation({
    required this.id,
    required this.name,
    this.code = '',
    this.latitude,
    this.longitude,
  });

  final String id;
  final String name;
  final String code;
  final double? latitude;
  final double? longitude;

  bool get hasPosition => latitude != null && longitude != null;

  factory SectorStation.fromJson(Map<String, dynamic> json) {
    return SectorStation(
      id: (json['station_id'] ?? json['id'] ?? '').toString(),
      name: (json['station_name'] ?? json['name'] ?? 'My station').toString(),
      code: (json['station_code'] ?? json['code'] ?? '').toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }
}

/// The square area around the station that the pack covers.
class SectorArea {
  const SectorArea({
    required this.stationName,
    required this.centerLat,
    required this.centerLng,
    required this.radiusKm,
    this.stationId = '',
    this.fromGps = false,
  });

  final String stationId;
  final String stationName;
  final double centerLat;
  final double centerLng;
  final double radiusKm;

  /// True when the station has no map position and the phone's GPS
  /// position was used as the middle of the sector.
  final bool fromGps;

  static const double kmPerDegree = 111.32;

  double get _latDelta => radiusKm / kmPerDegree;
  double get _lngDelta {
    final cosLat = math.cos(centerLat * math.pi / 180).abs();
    return radiusKm / (kmPerDegree * math.max(cosLat, 0.01));
  }

  double get south => (centerLat - _latDelta).clamp(-85.0, 85.0);
  double get north => (centerLat + _latDelta).clamp(-85.0, 85.0);
  double get west => (centerLng - _lngDelta).clamp(-180.0, 180.0);
  double get east => (centerLng + _lngDelta).clamp(-180.0, 180.0);

  bool contains(double lat, double lng) =>
      lat >= south && lat <= north && lng >= west && lng <= east;

  SectorArea withRadius(double km) => SectorArea(
    stationId: stationId,
    stationName: stationName,
    centerLat: centerLat,
    centerLng: centerLng,
    radiusKm: km,
    fromGps: fromGps,
  );

  Map<String, dynamic> toJson() => {
    'station_id': stationId,
    'station_name': stationName,
    'center_lat': centerLat,
    'center_lng': centerLng,
    'radius_km': radiusKm,
    'from_gps': fromGps,
  };

  factory SectorArea.fromJson(Map<String, dynamic> json) => SectorArea(
    stationId: (json['station_id'] ?? '').toString(),
    stationName: (json['station_name'] ?? 'My station').toString(),
    centerLat: (json['center_lat'] as num?)?.toDouble() ?? 0,
    centerLng: (json['center_lng'] as num?)?.toDouble() ?? 0,
    radiusKm: (json['radius_km'] as num?)?.toDouble() ?? 0,
    fromGps: json['from_gps'] == true,
  );
}

/// One map tile (slippy map numbering).
class SectorTile {
  const SectorTile(this.z, this.x, this.y);

  final int z;
  final int x;
  final int y;

  String get relativePath => 'tiles/$z/$x/$y.png';

  @override
  bool operator ==(Object other) =>
      other is SectorTile && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(z, x, y);

  @override
  String toString() => '$z/$x/$y';

  static int xFor(double lng, int z) {
    final n = 1 << z;
    final x = ((lng + 180) / 360 * n).floor();
    return x.clamp(0, n - 1);
  }

  static int yFor(double lat, int z) {
    final n = 1 << z;
    final rad = lat * math.pi / 180;
    final y =
        ((1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) / 2 * n)
            .floor();
    return y.clamp(0, n - 1);
  }

  /// All tiles of zoom [z] that touch [area].
  static List<SectorTile> forArea(SectorArea area, int z) {
    final xMin = xFor(area.west, z);
    final xMax = xFor(area.east, z);
    final yMin = yFor(area.north, z);
    final yMax = yFor(area.south, z);
    return [
      for (var x = xMin; x <= xMax; x++)
        for (var y = yMin; y <= yMax; y++) SectorTile(z, x, y),
    ];
  }
}

/// Which tiles will be downloaded for an area.
class SectorPackPlan {
  const SectorPackPlan({
    required this.area,
    required this.tiles,
    required this.detailRadiusKm,
    required this.minZoom,
    required this.maxZoom,
  });

  final SectorArea area;
  final List<SectorTile> tiles;

  /// How far from the middle zoom 13 to 15 reach. Smaller than the sector
  /// radius when the tile limit was reached.
  final double detailRadiusKm;
  final int minZoom;
  final int maxZoom;

  bool get detailTrimmed => detailRadiusKm < area.radiusKm;

  int get highZoomTileCount =>
      tiles.where((t) => t.z >= SectorPackService.highZoomFrom).length;

  int get estimatedBytes => tiles.length * SectorPackService.averageTileBytes;
}

/// What the screen shows while a pack downloads.
class SectorPackProgress {
  const SectorPackProgress({
    required this.step,
    required this.done,
    required this.total,
    this.tilesDone = 0,
    this.tilesTotal = 0,
  });

  /// Short words for the current step, for example "Map tiles".
  final String step;
  final int done;
  final int total;
  final int tilesDone;
  final int tilesTotal;

  double get fraction => total == 0 ? 0 : (done / total).clamp(0.0, 1.0);
}

/// Saved with the pack. Read back to show what is on the phone.
class SectorPackManifest {
  const SectorPackManifest({
    required this.area,
    required this.downloadedAt,
    required this.minZoom,
    required this.maxZoom,
    required this.detailRadiusKm,
    required this.tileCount,
    required this.failedTileCount,
    required this.shelterCount,
    required this.roadCount,
    required this.tileSource,
    DateTime? tilesFetchedAt,
    this.tileCacheTime = defaultTileCacheTime,
  }) : tilesFetchedAt = tilesFetchedAt ?? downloadedAt;

  static const int version = 1;
  static const Duration defaultTileCacheTime = Duration(days: 7);

  final SectorArea area;
  final DateTime downloadedAt;
  final int minZoom;
  final int maxZoom;
  final double detailRadiusKm;
  final int tileCount;
  final int failedTileCount;
  final int shelterCount;
  final int roadCount;
  final String tileSource;

  /// When the oldest tile in the pack was downloaded from the server.
  final DateTime tilesFetchedAt;
  final Duration tileCacheTime;

  /// True when the tiles are due to be downloaded again.
  bool tilesExpired(DateTime now) =>
      now.difference(tilesFetchedAt) >= tileCacheTime;

  Map<String, dynamic> toJson() => {
    'version': version,
    'area': area.toJson(),
    'downloaded_at': downloadedAt.toUtc().toIso8601String(),
    'min_zoom': minZoom,
    'max_zoom': maxZoom,
    'detail_radius_km': detailRadiusKm,
    'tile_count': tileCount,
    'failed_tile_count': failedTileCount,
    'shelter_count': shelterCount,
    'road_count': roadCount,
    'tile_source': tileSource,
    'tiles_fetched_at': tilesFetchedAt.toUtc().toIso8601String(),
    'tile_cache_seconds': tileCacheTime.inSeconds,
  };

  factory SectorPackManifest.fromJson(Map<String, dynamic> json) {
    return SectorPackManifest(
      area: SectorArea.fromJson(
        Map<String, dynamic>.from(json['area'] as Map? ?? const {}),
      ),
      downloadedAt:
          DateTime.tryParse((json['downloaded_at'] ?? '').toString())
              ?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      minZoom: (json['min_zoom'] as num?)?.toInt() ?? 10,
      maxZoom: (json['max_zoom'] as num?)?.toInt() ?? 15,
      detailRadiusKm: (json['detail_radius_km'] as num?)?.toDouble() ?? 0,
      tileCount: (json['tile_count'] as num?)?.toInt() ?? 0,
      failedTileCount: (json['failed_tile_count'] as num?)?.toInt() ?? 0,
      shelterCount: (json['shelter_count'] as num?)?.toInt() ?? 0,
      roadCount: (json['road_count'] as num?)?.toInt() ?? 0,
      tileSource: (json['tile_source'] ?? '').toString(),
      tilesFetchedAt: DateTime.tryParse(
        (json['tiles_fetched_at'] ?? '').toString(),
      )?.toLocal(),
      tileCacheTime: Duration(
        seconds:
            (json['tile_cache_seconds'] as num?)?.toInt() ??
            defaultTileCacheTime.inSeconds,
      ),
    );
  }
}

/// Thrown when the user cancels the download.
class SectorPackCancelled implements Exception {
  const SectorPackCancelled();

  @override
  String toString() => 'Download cancelled.';
}

/// A problem the responder can read and act on.
class SectorPackException implements Exception {
  const SectorPackException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The tile server refused the API key, so the download stops at once.
class SectorTileKeyException extends SectorPackException {
  const SectorTileKeyException()
    : super('Stadia Maps did not accept the API key. Check STADIA_API_KEY.');
}

/// Everything that needs the network. Tests replace it with a fake.
abstract class SectorPackRemote {
  /// The signed-in responder's station, or null when none is set.
  Future<SectorStation?> fetchMyStation();

  Future<List<Shelter>> fetchShelters(SectorArea area);

  Future<List<RoadStatus>> fetchRoads(SectorArea area);

  Future<Uint8List> downloadTile(SectorTile tile);

  /// Shortest cache time the tile server has sent, or null when it sent none.
  Duration? get tileCacheTime;
}

class SupabaseSectorPackRemote implements SectorPackRemote {
  SupabaseSectorPackRemote({
    this.client,
    http.Client? httpClient,
    this.apiKey = SectorPackService.stadiaApiKey,
  }) : _http = httpClient ?? http.Client();

  final String apiKey;
  Duration? _tileCacheTime;

  @override
  Duration? get tileCacheTime => _tileCacheTime;

  /// Tests pass a client. In the app this stays null.
  final SupabaseClient? client;
  final http.Client _http;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  static const Duration _timeout = Duration(seconds: 20);

  @override
  Future<SectorStation?> fetchMyStation() async {
    // get_my_station_area: migration 20261221000100_rqf386_my_station_area.
    final result = await _supabase.rpc('get_my_station_area').timeout(_timeout);
    if (result is! List || result.isEmpty) return null;
    return SectorStation.fromJson(
      Map<String, dynamic>.from(result.first as Map),
    );
  }

  @override
  Future<List<Shelter>> fetchShelters(SectorArea area) async {
    final rows = await _supabase
        .from('shelters')
        .select(
          'id, name, address, latitude, longitude, capacity, '
          'current_occupancy, status',
        )
        .gte('latitude', area.south)
        .lte('latitude', area.north)
        .gte('longitude', area.west)
        .lte('longitude', area.east)
        .limit(500)
        .timeout(_timeout);
    return [
      for (final row in rows) Shelter.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  @override
  Future<List<RoadStatus>> fetchRoads(SectorArea area) async {
    final rows = await _supabase
        .from('blocked_roads')
        .select()
        .inFilter('status', const ['pending', 'verified'])
        .gte('latitude', area.south)
        .lte('latitude', area.north)
        .gte('longitude', area.west)
        .lte('longitude', area.east)
        .order('created_at', ascending: false)
        .limit(500)
        .timeout(_timeout);
    return [
      for (final row in rows)
        RoadStatus.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  @override
  Future<Uint8List> downloadTile(SectorTile tile) async {
    final url = SectorPackService.tileUrlTemplate
        .replaceAll('{z}', '${tile.z}')
        .replaceAll('{x}', '${tile.x}')
        .replaceAll('{y}', '${tile.y}');
    // The key is added here only, so it is never saved on the phone.
    final uri = Uri.parse(url).replace(queryParameters: {'api_key': apiKey});
    final response = await _http
        // A browser sends its own User-Agent and does not let apps set it.
        .get(
          uri,
          headers: kIsWeb
              ? null
              : const {'User-Agent': SectorPackService.userAgent},
        )
        .timeout(_timeout);
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SectorTileKeyException();
    }
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw SectorPackException('Tile $tile failed (${response.statusCode}).');
    }
    final match = RegExp(r'max-age=(\d+)')
        .firstMatch(response.headers['cache-control'] ?? '');
    if (match != null) {
      final time = Duration(seconds: int.parse(match.group(1)!));
      if (_tileCacheTime == null || time < _tileCacheTime!) {
        _tileCacheTime = time;
      }
    }
    return response.bodyBytes;
  }
}

class SectorPackService {
  SectorPackService({
    SectorPackRemote? remote,
    Future<Directory> Function()? baseDirectory,
    DateTime Function()? now,
    SectorPackStore? store,
    this.apiKey = stadiaApiKey,
  }) : _remoteOverride = remote,
       _store = store ?? createSectorPackStore(baseDirectory: baseDirectory),
       _now = now ?? DateTime.now;

  final SectorPackRemote? _remoteOverride;
  SectorPackRemote? _defaultRemote;
  final SectorPackStore _store;
  final DateTime Function() _now;

  final String apiKey;

  /// False when the app was started without STADIA_API_KEY.
  bool get hasTileKey => apiKey.trim().isNotEmpty;

  SectorPackRemote get _remote =>
      _remoteOverride ??
      (_defaultRemote ??= SupabaseSectorPackRemote(apiKey: apiKey));

  static const String tileUrlTemplate =
      'https://tiles.stadiamaps.com/tiles/osm_bright/{z}/{x}/{y}.png';

  static const String stadiaApiKey = String.fromEnvironment('STADIA_API_KEY');

  static const String userAgent = 'com.mofusand.resqflood (sector map pack)';
  static const String attribution =
      '© Stadia Maps © OpenMapTiles © OpenStreetMap';

  static const String packFolderName = 'sector_pack';
  static const String _tempFolderName = 'sector_pack_tmp';
  static const String manifestFile = 'manifest.json';
  static const String sheltersFile = 'shelters.json';
  static const String roadsFile = 'roads.json';

  static const int minZoom = 10;
  static const int maxZoom = 15;
  static const int highZoomFrom = 13;

  /// Sector sizes the responder can choose (km from the station).
  static const List<double> radiusChoicesKm = [5, 10, 15];
  static const double defaultRadiusKm = 10;

  /// Keeps a very large sector to a sensible number of detailed tiles.
  static const int highZoomTileLimit = 3000;

  /// Stadia Maps terms: at most 100 MB of cached tiles on one device.
  static const int maxTileBytes = 100 * 1024 * 1024;

  static const int averageTileBytes = 15 * 1024;
  static const int _parallelDownloads = 2;

  /// The download fails when more than this share of tiles fail.
  static const double _maxFailedShare = 0.1;

  // ---------------------------------------------------------------- plan --

  /// Zoom 10 to 12 cover the whole [area]. Zoom 13 to 15 cover the whole
  /// area too, unless that needs more than [highZoomLimit] tiles; then the
  /// detailed zooms only cover a smaller square around the middle.
  static SectorPackPlan plan(SectorArea area, {int? highZoomLimit}) {
    final limit = highZoomLimit ?? highZoomTileLimit;

    final tiles = <SectorTile>[
      for (var z = minZoom; z < highZoomFrom; z++)
        ...SectorTile.forArea(area, z),
    ];

    List<SectorTile> highTiles(SectorArea a) => [
      for (var z = highZoomFrom; z <= maxZoom; z++) ...SectorTile.forArea(a, z),
    ];

    var detailRadius = area.radiusKm;
    var detail = highTiles(area);
    while (detail.length > limit && detailRadius > 0.5) {
      detailRadius = detailRadius * 0.9;
      detail = highTiles(area.withRadius(detailRadius));
    }
    if (detail.length > limit) detail = detail.take(limit).toList();

    tiles.addAll(detail);
    return SectorPackPlan(
      area: area,
      tiles: tiles,
      detailRadiusKm: detailRadius,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
  }

  // ------------------------------------------------------------- station --

  /// The station of the signed-in responder (needs a connection).
  Future<SectorStation?> loadMyStation() =>
      _guard(() => _remote.fetchMyStation(), 'Could not load your station.');

  // ------------------------------------------------------------ download --

  /// Downloads the pack for [area]. Replaces the old pack only when all of
  /// it is saved. [isCancelled] is checked between tiles.
  Future<SectorPackManifest> download(
    SectorArea area, {
    void Function(SectorPackProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!hasTileKey) {
      throw const SectorPackException(
        'No map key. Start the app with --dart-define=STADIA_API_KEY=...',
      );
    }
    final packPlan = plan(area);
    await _store.clear(_tempFolderName);

    final tilesTotal = packPlan.tiles.length;
    final total = tilesTotal + 2; // + shelters + roads
    var done = 0;
    var tilesDone = 0;

    void report(String step) => onProgress?.call(
      SectorPackProgress(
        step: step,
        done: done,
        total: total,
        tilesDone: tilesDone,
        tilesTotal: tilesTotal,
      ),
    );

    void checkCancel() {
      if (isCancelled?.call() == true) throw const SectorPackCancelled();
    }

    Future<void> writeJson(String name, Object value) async {
      await _store.write(_tempFolderName, name, utf8.encode(jsonEncode(value)));
    }

    try {
      // 1. Shelters.
      report('Shelters');
      checkCancel();
      final shelters = await _guard(
        () => _remote.fetchShelters(area),
        'Could not download shelters. Check your connection.',
      );
      await writeJson(sheltersFile, [for (final s in shelters) s.toJson()]);
      done++;

      // 2. Road status.
      report('Road status');
      checkCancel();
      final roads = await _guard(
        () => _remote.fetchRoads(area),
        'Could not download road status. Check your connection.',
      );
      await writeJson(roadsFile, [for (final r in roads) _roadToJson(r)]);
      done++;

      // Old tiles are reused only when they came from the same server and
      // are still within its cache time.
      final oldManifest = await loadManifest();
      final canReuse =
          oldManifest != null &&
          oldManifest.tileSource == tileUrlTemplate &&
          !oldManifest.tilesExpired(_now());
      DateTime? oldestReused;
      var tileBytes = 0;
      var stopped = false;

      // 3. Map tiles, 2 at a time.
      report('Map tiles');
      var failed = 0;
      var next = 0;

      Future<void> worker() async {
        while (true) {
          checkCancel();
          if (stopped || next >= tilesTotal) return;
          final tile = packPlan.tiles[next++];
          final old = canReuse
              ? await _store.read(packFolderName, tile.relativePath)
              : null;
          if (old != null) {
            // Already saved: reuse it, do not ask the server again.
            await _store.write(_tempFolderName, tile.relativePath, old);
            oldestReused = oldManifest!.tilesFetchedAt;
            tileBytes += old.length;
          } else {
            try {
              final bytes = await _remote.downloadTile(tile);
              await _store.write(_tempFolderName, tile.relativePath, bytes);
              tileBytes += bytes.length;
            } on SectorPackCancelled {
              rethrow;
            } on SectorTileKeyException {
              stopped = true;
              rethrow;
            } catch (_) {
              failed++;
            }
          }
          if (tileBytes > maxTileBytes) {
            stopped = true;
            throw const SectorPackException(
              'This sector needs more than 100 MB of map tiles. '
              'Choose a smaller area.',
            );
          }
          tilesDone++;
          done++;
          report('Map tiles');
        }
      }

      await Future.wait([
        for (var i = 0; i < math.min(_parallelDownloads, tilesTotal); i++)
          worker(),
      ]);
      checkCancel();

      if (tilesTotal > 0 && failed / tilesTotal > _maxFailedShare) {
        throw SectorPackException(
          '$failed of $tilesTotal map tiles failed. '
          'Check your connection and try again.',
        );
      }

      final manifest = SectorPackManifest(
        area: area,
        downloadedAt: _now(),
        minZoom: packPlan.minZoom,
        maxZoom: packPlan.maxZoom,
        detailRadiusKm: packPlan.detailRadiusKm,
        tileCount: tilesTotal - failed,
        failedTileCount: failed,
        shelterCount: shelters.length,
        roadCount: roads.length,
        tileSource: tileUrlTemplate,
        tilesFetchedAt: oldestReused ?? _now(),
        tileCacheTime: oldestReused != null
            ? oldManifest!.tileCacheTime
            : _remote.tileCacheTime ?? SectorPackManifest.defaultTileCacheTime,
      );
      await writeJson(manifestFile, manifest.toJson());

      // 4. Swap the new pack in.
      await _store.replace(_tempFolderName, packFolderName);
      report('Saved');
      return manifest;
    } catch (_) {
      await _store.clear(_tempFolderName);
      rethrow;
    }
  }

  // ---------------------------------------------------------------- read --

  Future<Uint8List?> readTile(SectorTile tile) =>
      _store.read(packFolderName, tile.relativePath);

  /// Every saved tile of the pack, for the offline map.
  Future<Map<SectorTile, Uint8List>> loadTiles() async {
    final manifest = await loadManifest();
    if (manifest == null) return const {};
    final tiles = <SectorTile, Uint8List>{};
    for (final tile in plan(manifest.area).tiles) {
      final bytes = await readTile(tile);
      if (bytes != null) tiles[tile] = bytes;
    }
    return tiles;
  }

  Future<SectorPackManifest?> loadManifest() async {
    final json = await _readJson(manifestFile);
    if (json is! Map) return null;
    return SectorPackManifest.fromJson(Map<String, dynamic>.from(json));
  }

  Future<List<Shelter>> loadShelters() async {
    final json = await _readJson(sheltersFile);
    if (json is! List) return const [];
    return [
      for (final row in json)
        if (row is Map) Shelter.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<List<RoadStatus>> loadRoads() async {
    final json = await _readJson(roadsFile);
    if (json is! List) return const [];
    return [
      for (final row in json)
        if (row is Map) RoadStatus.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  /// Bytes used by the saved pack (0 when there is none).
  Future<int> packSizeBytes() => _store.size(packFolderName);

  /// Deletes the pack. Returns the bytes freed.
  Future<int> deletePack() async {
    final size = await packSizeBytes();
    await _store.clear(packFolderName);
    await _store.clear(_tempFolderName);
    return size;
  }

  // ------------------------------------------------------------- helpers --

  Future<Object?> _readJson(String name) async {
    try {
      final bytes = await _store.read(packFolderName, name);
      return bytes == null ? null : jsonDecode(utf8.decode(bytes));
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> _roadToJson(RoadStatus road) => {
    'id': road.id,
    'road_name': road.roadName,
    'status': road.status,
    'note': road.note,
    'water_level': road.waterLevel,
    'obstacle': road.obstacle,
    'latitude': road.latitude,
    'longitude': road.longitude,
    'verified_at': road.verifiedAt?.toUtc().toIso8601String(),
    // RQF-341: without these a closed road could look passable offline.
    ...road.flood.toJson(),
  };

  static Future<T> _guard<T>(
    Future<T> Function() action,
    String message,
  ) async {
    try {
      return await action();
    } on SectorPackCancelled {
      rethrow;
    } on SectorPackException {
      rethrow;
    } catch (_) {
      throw SectorPackException(message);
    }
  }

  /// "1.2 MB" style text.
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
