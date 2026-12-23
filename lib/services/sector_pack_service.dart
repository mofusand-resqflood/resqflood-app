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
// Tile server usage rules (tile.openstreetmap.org):
//  * the app's own User-Agent is sent with every tile request
//  * only 2 tiles are downloaded at a time
//  * at most 250 tiles at zoom 13 and higher. When the sector is bigger, the
//    detailed zooms (13 to 15) only cover the middle of the sector, around the
//    station. Zoom 10 to 12 always cover the whole sector.
//  * tiles already in the old pack are reused instead of downloaded again
//  * the map shows "© OpenStreetMap contributors"
// To use a tile server that allows bigger offline downloads, pass it at build
// time: --dart-define=SECTOR_TILE_URL=https://your.server/{z}/{x}/{y}.png
// No key is stored in the code.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/road_status.dart';
import '../models/shelter.dart';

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
  });

  static const int version = 1;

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

/// Everything that needs the network. Tests replace it with a fake.
abstract class SectorPackRemote {
  /// The signed-in responder's station, or null when none is set.
  Future<SectorStation?> fetchMyStation();

  Future<List<Shelter>> fetchShelters(SectorArea area);

  Future<List<RoadStatus>> fetchRoads(SectorArea area);

  Future<Uint8List> downloadTile(SectorTile tile);
}

class SupabaseSectorPackRemote implements SectorPackRemote {
  SupabaseSectorPackRemote({this.client, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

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
    final response = await _http
        .get(
          Uri.parse(url),
          headers: const {'User-Agent': SectorPackService.userAgent},
        )
        .timeout(_timeout);
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw SectorPackException('Tile $tile failed (${response.statusCode}).');
    }
    return response.bodyBytes;
  }
}

class SectorPackService {
  SectorPackService({
    SectorPackRemote? remote,
    Future<Directory> Function()? baseDirectory,
    DateTime Function()? now,
  }) : _remoteOverride = remote,
       _baseDirectory = baseDirectory ?? getApplicationDocumentsDirectory,
       _now = now ?? DateTime.now;

  final SectorPackRemote? _remoteOverride;
  SectorPackRemote? _defaultRemote;
  final Future<Directory> Function() _baseDirectory;
  final DateTime Function() _now;

  SectorPackRemote get _remote =>
      _remoteOverride ?? (_defaultRemote ??= SupabaseSectorPackRemote());

  static const String defaultTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Change with --dart-define=SECTOR_TILE_URL=...
  static const String tileUrlTemplate = String.fromEnvironment(
    'SECTOR_TILE_URL',
    defaultValue: defaultTileUrl,
  );

  static bool get usesOsmTileServer => tileUrlTemplate == defaultTileUrl;

  static const String userAgent = 'com.mofusand.resqflood (sector map pack)';
  static const String attribution = '© OpenStreetMap contributors';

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

  /// OSM tile policy: at most 250 tiles at zoom 13 and higher.
  static const int osmHighZoomTileLimit = 250;

  /// Limit when a server that allows offline use is set with SECTOR_TILE_URL.
  static const int customHighZoomTileLimit = 3000;

  static int get highZoomTileLimit =>
      usesOsmTileServer ? osmHighZoomTileLimit : customHighZoomTileLimit;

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
    final packPlan = plan(area);
    final base = await _baseDirectory();
    final temp = Directory(p.join(base.path, _tempFolderName));
    final finalDir = Directory(p.join(base.path, packFolderName));
    await _deleteQuietly(temp);
    await temp.create(recursive: true);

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
      await File(p.join(temp.path, name)).writeAsString(jsonEncode(value));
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

      // 3. Map tiles, 2 at a time.
      report('Map tiles');
      var failed = 0;
      var next = 0;

      Future<void> worker() async {
        while (true) {
          checkCancel();
          if (next >= tilesTotal) return;
          final tile = packPlan.tiles[next++];
          final target = File(p.join(temp.path, tile.relativePath));
          await target.parent.create(recursive: true);

          final old = File(p.join(finalDir.path, tile.relativePath));
          if (await old.exists()) {
            // Already on the phone: reuse it, do not ask the server again.
            await old.copy(target.path);
          } else {
            try {
              final bytes = await _remote.downloadTile(tile);
              await target.writeAsBytes(bytes, flush: false);
            } on SectorPackCancelled {
              rethrow;
            } catch (_) {
              failed++;
            }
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
      );
      await writeJson(manifestFile, manifest.toJson());

      // 4. Swap the new pack in.
      await _deleteQuietly(finalDir);
      await temp.rename(finalDir.path);
      report('Saved');
      return manifest;
    } catch (_) {
      await _deleteQuietly(temp);
      rethrow;
    }
  }

  // ---------------------------------------------------------------- read --

  Future<Directory?> packDirectory() async {
    final base = await _baseDirectory();
    final dir = Directory(p.join(base.path, packFolderName));
    if (!await File(p.join(dir.path, manifestFile)).exists()) return null;
    return dir;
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
  Future<int> packSizeBytes() async {
    final dir = await packDirectory();
    if (dir == null) return 0;
    var size = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) size += await entity.length();
    }
    return size;
  }

  /// Deletes the pack. Returns the bytes freed.
  Future<int> deletePack() async {
    final size = await packSizeBytes();
    final base = await _baseDirectory();
    await _deleteQuietly(Directory(p.join(base.path, packFolderName)));
    await _deleteQuietly(Directory(p.join(base.path, _tempFolderName)));
    return size;
  }

  // ------------------------------------------------------------- helpers --

  Future<Object?> _readJson(String name) async {
    final dir = await packDirectory();
    if (dir == null) return null;
    final file = File(p.join(dir.path, name));
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString());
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

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Nothing more to do; the next download cleans up.
    }
  }

  /// "1.2 MB" style text.
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}