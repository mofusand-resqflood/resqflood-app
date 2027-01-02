// ResQFlood | Resident | Offline: Download My Area (RQF-332)
//
// Downloads one "offline pack" for the area around the resident:
//   * map tiles for the selected area (a few zoom levels)
//   * the shelter list and verified blocked roads inside the area
//   * safety tips and emergency topics
//   * the flood depth model file
//
// The pack is written to a temporary folder first. Only when every part is
// saved is it moved to its final folder, so a failed or cancelled download
// never breaks a pack that was already on the phone.
//
// Folder layout (inside the app support folder):
//   offline_pack/
//     manifest.json
//     shelters.json
//     blocked_roads.json
//     safety_tips.json
//     topics.json
//     model/flood_depth.tflite
//     tiles/{z}/{x}/{y}.png

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/blocked_road.dart';
import '../models/shelter.dart';
import 'depth_estimator.dart';
import 'safety_guidance_service.dart';

/// The area the resident wants to save: a circle around [center].
class OfflineArea {
  const OfflineArea({
    required this.center,
    required this.radiusKm,
    required this.label,
  });

  final LatLng center;
  final double radiusKm;
  final String label;

  double get south => center.latitude - radiusKm / _kmPerDegree;
  double get north => center.latitude + radiusKm / _kmPerDegree;

  double get _lngDegrees {
    final cosLat = math.cos(center.latitude * math.pi / 180).abs();
    return radiusKm / (_kmPerDegree * math.max(cosLat, 0.01));
  }

  double get west => center.longitude - _lngDegrees;
  double get east => center.longitude + _lngDegrees;

  LatLngBounds get bounds =>
      LatLngBounds(LatLng(south, west), LatLng(north, east));

  bool contains(double latitude, double longitude) {
    const distance = Distance();
    final km = distance.as(
      LengthUnit.Kilometer,
      center,
      LatLng(latitude, longitude),
    );
    return km <= radiusKm;
  }

  Map<String, dynamic> toJson() => {
        'latitude': center.latitude,
        'longitude': center.longitude,
        'radius_km': radiusKm,
        'label': label,
      };

  factory OfflineArea.fromJson(Map<String, dynamic> json) => OfflineArea(
        center: LatLng(
          (json['latitude'] as num?)?.toDouble() ?? 0,
          (json['longitude'] as num?)?.toDouble() ?? 0,
        ),
        radiusKm: (json['radius_km'] as num?)?.toDouble() ?? 0,
        label: json['label']?.toString() ?? '',
      );

  static const double _kmPerDegree = 111.32;
}

/// One map tile (slippy map numbering).
@immutable
class OfflineTile {
  const OfflineTile(this.z, this.x, this.y);

  final int z;
  final int x;
  final int y;

  String get relativePath => 'tiles/$z/$x/$y.png';

  @override
  bool operator ==(Object other) =>
      other is OfflineTile && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(z, x, y);
}

/// The plan shown to the resident before the download starts.
class OfflinePackPlan {
  const OfflinePackPlan({
    required this.area,
    required this.minZoom,
    required this.maxZoom,
    required this.tiles,
  });

  final OfflineArea area;
  final int minZoom;
  final int maxZoom;
  final List<OfflineTile> tiles;

  /// Rough size before download: about 15 KB per map tile plus ~1 MB for
  /// the lists, tips, topics and model file.
  int get estimatedBytes =>
      tiles.length * OfflinePackService.averageTileBytes + 1024 * 1024;
}

enum OfflinePackStage {
  preparing,
  mapTiles,
  shelters,
  blockedRoads,
  safetyTips,
  topics,
  depthModel,
  finishing,
  done,
}

extension OfflinePackStageLabel on OfflinePackStage {
  String get label {
    switch (this) {
      case OfflinePackStage.preparing:
        return 'Preparing';
      case OfflinePackStage.mapTiles:
        return 'Downloading map tiles';
      case OfflinePackStage.shelters:
        return 'Saving shelter list';
      case OfflinePackStage.blockedRoads:
        return 'Saving blocked roads';
      case OfflinePackStage.safetyTips:
        return 'Saving safety tips';
      case OfflinePackStage.topics:
        return 'Saving emergency topics';
      case OfflinePackStage.depthModel:
        return 'Downloading depth model';
      case OfflinePackStage.finishing:
        return 'Finishing';
      case OfflinePackStage.done:
        return 'Done';
    }
  }
}

/// Live progress for the download screen.
class OfflinePackProgress {
  const OfflinePackProgress({
    required this.stage,
    required this.completedSteps,
    required this.totalSteps,
    required this.bytesSaved,
    this.tilesDone = 0,
    this.tilesTotal = 0,
  });

  final OfflinePackStage stage;
  final int completedSteps;
  final int totalSteps;
  final int bytesSaved;
  final int tilesDone;
  final int tilesTotal;

  double get fraction =>
      totalSteps <= 0 ? 0 : (completedSteps / totalSteps).clamp(0.0, 1.0);
}

/// Where the saved depth model came from.
enum DepthModelSource { server, bundled, missing }

/// Summary of a saved pack (read from manifest.json).
class OfflinePackManifest {
  const OfflinePackManifest({
    required this.area,
    required this.createdAt,
    required this.minZoom,
    required this.maxZoom,
    required this.tileCount,
    required this.failedTileCount,
    required this.shelterCount,
    required this.blockedRoadCount,
    required this.safetyTipCount,
    required this.topicCount,
    required this.depthModelSource,
    required this.depthModelBytes,
    required this.depthModelValid,
    required this.totalBytes,
  });

  final OfflineArea area;
  final DateTime createdAt;
  final int minZoom;
  final int maxZoom;
  final int tileCount;
  final int failedTileCount;
  final int shelterCount;
  final int blockedRoadCount;
  final int safetyTipCount;
  final int topicCount;
  final DepthModelSource depthModelSource;
  final int depthModelBytes;
  final bool depthModelValid;
  final int totalBytes;

  Map<String, dynamic> toJson() => {
        'version': OfflinePackService.manifestVersion,
        'area': area.toJson(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'min_zoom': minZoom,
        'max_zoom': maxZoom,
        'tile_count': tileCount,
        'failed_tile_count': failedTileCount,
        'shelter_count': shelterCount,
        'blocked_road_count': blockedRoadCount,
        'safety_tip_count': safetyTipCount,
        'topic_count': topicCount,
        'depth_model_source': depthModelSource.name,
        'depth_model_bytes': depthModelBytes,
        'depth_model_valid': depthModelValid,
        'total_bytes': totalBytes,
      };

  factory OfflinePackManifest.fromJson(Map<String, dynamic> json) {
    int asInt(Object? value) => (value as num?)?.toInt() ?? 0;
    final rawArea = json['area'];
    return OfflinePackManifest(
      area: OfflineArea.fromJson(
        rawArea is Map ? Map<String, dynamic>.from(rawArea) : const {},
      ),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ??
              DateTime.fromMillisecondsSinceEpoch(0),
      minZoom: asInt(json['min_zoom']),
      maxZoom: asInt(json['max_zoom']),
      tileCount: asInt(json['tile_count']),
      failedTileCount: asInt(json['failed_tile_count']),
      shelterCount: asInt(json['shelter_count']),
      blockedRoadCount: asInt(json['blocked_road_count']),
      safetyTipCount: asInt(json['safety_tip_count']),
      topicCount: asInt(json['topic_count']),
      depthModelSource: DepthModelSource.values.firstWhere(
        (value) => value.name == json['depth_model_source'],
        orElse: () => DepthModelSource.missing,
      ),
      depthModelBytes: asInt(json['depth_model_bytes']),
      depthModelValid: json['depth_model_valid'] == true,
      totalBytes: asInt(json['total_bytes']),
    );
  }

  OfflinePackManifest withTotalBytes(int bytes) => OfflinePackManifest(
        area: area,
        createdAt: createdAt,
        minZoom: minZoom,
        maxZoom: maxZoom,
        tileCount: tileCount,
        failedTileCount: failedTileCount,
        shelterCount: shelterCount,
        blockedRoadCount: blockedRoadCount,
        safetyTipCount: safetyTipCount,
        topicCount: topicCount,
        depthModelSource: depthModelSource,
        depthModelBytes: depthModelBytes,
        depthModelValid: depthModelValid,
        totalBytes: bytes,
      );
}

/// Thrown when the resident presses Cancel.
class OfflinePackCancelled implements Exception {
  const OfflinePackCancelled();

  @override
  String toString() => 'Download cancelled.';
}

/// Thrown with a message that is safe to show to the resident.
class OfflinePackException implements Exception {
  const OfflinePackException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Everything that needs the internet. Replaced by a fake in tests.
abstract class OfflinePackRemote {
  Future<List<Shelter>> fetchShelters(OfflineArea area);

  Future<List<BlockedRoad>> fetchBlockedRoads(OfflineArea area);

  Future<Uint8List> downloadTile(OfflineTile tile);

  /// Returns null when the server has no model file.
  Future<Uint8List?> downloadDepthModel();
}

/// Real remote: Supabase tables + storage, and the map tile server.
class SupabaseOfflinePackRemote implements OfflinePackRemote {
  SupabaseOfflinePackRemote({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<List<Shelter>> fetchShelters(OfflineArea area) async {
    final rows = await _client
        .from('shelters')
        .select(
          'id, name, address, latitude, longitude, capacity, '
          'current_occupancy, status',
        )
        .neq('status', 'closed')
        .gte('latitude', area.south)
        .lte('latitude', area.north)
        .gte('longitude', area.west)
        .lte('longitude', area.east);

    return rows
        .map((row) => Shelter.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  @override
  Future<List<BlockedRoad>> fetchBlockedRoads(OfflineArea area) async {
    final rows = await _client
        .from('blocked_roads')
        .select(
          'id, road_name, note, latitude, longitude, status, verified_at',
        )
        .eq('status', 'verified')
        .gte('latitude', area.south)
        .lte('latitude', area.north)
        .gte('longitude', area.west)
        .lte('longitude', area.east);

    return rows
        .map((row) => BlockedRoad.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  @override
  Future<Uint8List> downloadTile(OfflineTile tile) async {
    final url = OfflinePackService.tileUrlTemplate
        .replaceAll('{z}', '${tile.z}')
        .replaceAll('{x}', '${tile.x}')
        .replaceAll('{y}', '${tile.y}');

    final response = await _http
        .get(
          Uri.parse(url),
          headers: const {'User-Agent': OfflinePackService.userAgent},
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw HttpException('Tile ${tile.z}/${tile.x}/${tile.y} failed '
          '(${response.statusCode}).');
    }
    return response.bodyBytes;
  }

  @override
  Future<Uint8List?> downloadDepthModel() async {
    try {
      final bytes = await _client.storage
          .from(OfflinePackService.depthModelBucket)
          .download(OfflinePackService.depthModelObject)
          .timeout(const Duration(seconds: 60));
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      // No bucket or no file yet: the bundled model is used instead.
      return null;
    }
  }
}

/// Builds, reads and deletes the resident's offline pack.
class OfflinePackService {
  OfflinePackService({
    OfflinePackRemote? remote,
    Future<Directory> Function()? baseDirectory,
    List<Map<String, dynamic>> Function()? safetyTipsBuilder,
    Future<List<Map<String, dynamic>>> Function()? topicsLoader,
    Future<Uint8List?> Function()? bundledModelLoader,
    DateTime Function()? clock,
  })  : _remoteOverride = remote,
        _baseDirectory = baseDirectory ?? getApplicationSupportDirectory,
        _safetyTipsBuilder = safetyTipsBuilder ?? defaultSafetyTips,
        _topicsLoader = topicsLoader ?? defaultTopics,
        _bundledModelLoader = bundledModelLoader ?? defaultBundledModel,
        _clock = clock ?? DateTime.now;

  static final OfflinePackService instance = OfflinePackService();

  static const int manifestVersion = 1;
  static const String packFolderName = 'offline_pack';
  static const String _tempFolderName = 'offline_pack_tmp';

  /// Map tiles. The same server the app maps already use. You can point it
  /// at another server with --dart-define=OFFLINE_TILE_URL=...
  static const String tileUrlTemplate = String.fromEnvironment(
    'OFFLINE_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  static const String userAgent = 'com.mofusand.resqflood (offline pack)';

  /// Optional Supabase Storage location of a trained depth model.
  static const String depthModelBucket = 'ml-models';
  static const String depthModelObject = 'flood_depth.tflite';

  static const int defaultMinZoom = 12;
  static const int defaultMaxZoom = 15;

  /// Hard limit so one pack stays small and polite to the tile server.
  static const int maxTiles = 400;
  static const int averageTileBytes = 15 * 1024;

  /// Two downloads at a time (tile server usage policy limit).
  static const int _parallelTileDownloads = 2;

  /// If more than this share of tiles fail, the download fails.
  static const double _maxFailedTileShare = 0.1;

  final OfflinePackRemote? _remoteOverride;
  OfflinePackRemote? _defaultRemote;
  final Future<Directory> Function() _baseDirectory;
  final List<Map<String, dynamic>> Function() _safetyTipsBuilder;
  final Future<List<Map<String, dynamic>>> Function() _topicsLoader;
  final Future<Uint8List?> Function() _bundledModelLoader;
  final DateTime Function() _clock;

  bool _cancelRequested = false;
  bool _running = false;

  bool get isDownloading => _running;

  OfflinePackRemote get _remote =>
      _remoteOverride ?? (_defaultRemote ??= SupabaseOfflinePackRemote());

  // ---------------------------------------------------------------------
  // Planning
  // ---------------------------------------------------------------------

  /// Works out which tiles to download. If the area is too big for
  /// [maxTiles], the most detailed zoom levels are dropped first.
  OfflinePackPlan planFor(
    OfflineArea area, {
    int minZoom = defaultMinZoom,
    int maxZoom = defaultMaxZoom,
  }) {
    var topZoom = maxZoom;
    var tiles = tilesFor(area, minZoom, topZoom);
    while (tiles.length > maxTiles && topZoom > minZoom) {
      topZoom--;
      tiles = tilesFor(area, minZoom, topZoom);
    }
    return OfflinePackPlan(
      area: area,
      minZoom: minZoom,
      maxZoom: topZoom,
      tiles: tiles,
    );
  }

  static List<OfflineTile> tilesFor(OfflineArea area, int minZoom, int maxZoom) {
    final tiles = <OfflineTile>[];
    for (var z = minZoom; z <= maxZoom; z++) {
      final xMin = _lngToTileX(area.west, z);
      final xMax = _lngToTileX(area.east, z);
      final yMin = _latToTileY(area.north, z);
      final yMax = _latToTileY(area.south, z);
      for (var x = xMin; x <= xMax; x++) {
        for (var y = yMin; y <= yMax; y++) {
          tiles.add(OfflineTile(z, x, y));
        }
      }
    }
    return tiles;
  }

  static int _lngToTileX(double lng, int z) {
    final n = 1 << z;
    final x = ((lng + 180) / 360 * n).floor();
    return x.clamp(0, n - 1);
  }

  static int _latToTileY(double lat, int z) {
    final n = 1 << z;
    final clamped = lat.clamp(-85.0511, 85.0511);
    final rad = clamped * math.pi / 180;
    final y = ((1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) /
            2 *
            n)
        .floor();
    return y.clamp(0, n - 1);
  }

  // ---------------------------------------------------------------------
  // Download
  // ---------------------------------------------------------------------

  /// Asks a running download to stop. The old pack (if any) is kept.
  void cancel() {
    if (_running) _cancelRequested = true;
  }

  /// Downloads the whole pack. Calls [onProgress] as each part is saved.
  /// Replaces the old pack only after everything is saved.
  Future<OfflinePackManifest> download(
    OfflinePackPlan plan, {
    void Function(OfflinePackProgress progress)? onProgress,
  }) async {
    if (kIsWeb) {
      throw const OfflinePackException(
        'Offline download is only available in the phone app.',
      );
    }
    if (_running) {
      throw const OfflinePackException('A download is already running.');
    }

    _running = true;
    _cancelRequested = false;

    final base = await _baseDirectory();
    final temp = Directory(_join(base.path, _tempFolderName));

    const otherSteps = 6; // shelters, roads, tips, topics, model, finishing
    final totalSteps = plan.tiles.length + otherSteps;
    var completed = 0;
    var bytesSaved = 0;
    var tilesDone = 0;

    void report(OfflinePackStage stage) {
      onProgress?.call(OfflinePackProgress(
        stage: stage,
        completedSteps: completed,
        totalSteps: totalSteps,
        bytesSaved: bytesSaved,
        tilesDone: tilesDone,
        tilesTotal: plan.tiles.length,
      ));
    }

    Future<void> writeBytes(String relativePath, List<int> bytes) async {
      final file = File(_join(temp.path, relativePath));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: false);
      bytesSaved += bytes.length;
    }

    Future<void> writeJson(String name, Object value) =>
        writeBytes(name, utf8.encode(jsonEncode(value)));

    try {
      report(OfflinePackStage.preparing);
      if (await temp.exists()) await temp.delete(recursive: true);
      await temp.create(recursive: true);

      // 1. Map tiles.
      report(OfflinePackStage.mapTiles);
      var failedTiles = 0;
      var next = 0;

      Future<void> worker() async {
        while (true) {
          _throwIfCancelled();
          if (next >= plan.tiles.length) return;
          final tile = plan.tiles[next++];

          Uint8List? bytes;
          for (var attempt = 0; attempt < 2 && bytes == null; attempt++) {
            _throwIfCancelled();
            try {
              bytes = await _remote.downloadTile(tile);
            } catch (_) {
              bytes = null;
            }
          }

          if (bytes == null) {
            failedTiles++;
          } else {
            await writeBytes(tile.relativePath, bytes);
          }
          tilesDone++;
          completed++;
          report(OfflinePackStage.mapTiles);
        }
      }

      await Future.wait(
        List.generate(_parallelTileDownloads, (_) => worker()),
      );

      if (plan.tiles.isNotEmpty &&
          failedTiles > plan.tiles.length * _maxFailedTileShare) {
        throw const OfflinePackException(
          'Could not download the map. Check your internet and try again.',
        );
      }

      // 2. Shelter list.
      _throwIfCancelled();
      report(OfflinePackStage.shelters);
      final shelters = await _guardNetwork(
        () => _remote.fetchShelters(plan.area),
        'Could not download the shelter list.',
      );
      final sheltersInArea = shelters
          .where((s) => plan.area.contains(s.latitude, s.longitude))
          .toList();
      await writeJson(
        'shelters.json',
        sheltersInArea.map((s) => s.toJson()).toList(),
      );
      completed++;

      // 3. Blocked roads.
      _throwIfCancelled();
      report(OfflinePackStage.blockedRoads);
      final roads = await _guardNetwork(
        () => _remote.fetchBlockedRoads(plan.area),
        'Could not download the blocked roads.',
      );
      final roadsInArea = roads
          .where((r) => plan.area.contains(r.latitude, r.longitude))
          .toList();
      await writeJson(
        'blocked_roads.json',
        roadsInArea.map((r) => r.toJson()).toList(),
      );
      completed++;

      // 4. Safety tips.
      _throwIfCancelled();
      report(OfflinePackStage.safetyTips);
      final tips = _safetyTipsBuilder();
      await writeJson('safety_tips.json', tips);
      completed++;

      // 5. Emergency topics.
      _throwIfCancelled();
      report(OfflinePackStage.topics);
      final topics = await _topicsLoader();
      await writeJson('topics.json', topics);
      completed++;

      // 6. Depth model: server copy first, bundled copy as fallback.
      _throwIfCancelled();
      report(OfflinePackStage.depthModel);
      var modelSource = DepthModelSource.missing;
      Uint8List? model = await _remote.downloadDepthModel();
      if (model != null && model.isNotEmpty) {
        modelSource = DepthModelSource.server;
      } else {
        model = await _bundledModelLoader();
        if (model != null) modelSource = DepthModelSource.bundled;
      }
      final modelBytes = model ?? Uint8List(0);
      if (modelSource != DepthModelSource.missing) {
        await writeBytes('model/$depthModelObject', modelBytes);
      }
      completed++;

      // 7. Manifest, then swap the folders.
      _throwIfCancelled();
      report(OfflinePackStage.finishing);
      var manifest = OfflinePackManifest(
        area: plan.area,
        createdAt: _clock(),
        minZoom: plan.minZoom,
        maxZoom: plan.maxZoom,
        tileCount: plan.tiles.length - failedTiles,
        failedTileCount: failedTiles,
        shelterCount: sheltersInArea.length,
        blockedRoadCount: roadsInArea.length,
        safetyTipCount: tips.length,
        topicCount: topics.length,
        depthModelSource: modelSource,
        depthModelBytes: modelBytes.length,
        depthModelValid: isValidTfliteModel(modelBytes),
        totalBytes: 0,
      );
      // The manifest holds the pack size, and its own size is part of it,
      // so write it until the size it states matches the real size.
      final manifestFile = File(_join(temp.path, 'manifest.json'));
      var size = 0;
      for (var attempt = 0; attempt < 4; attempt++) {
        await manifestFile.writeAsString(
          jsonEncode(manifest.toJson()),
          flush: true,
        );
        size = await _folderSize(temp);
        if (size == manifest.totalBytes) break;
        manifest = manifest.withTotalBytes(size);
      }

      _throwIfCancelled();
      final finalDir = Directory(_join(base.path, packFolderName));
      if (await finalDir.exists()) await finalDir.delete(recursive: true);
      await temp.rename(finalDir.path);

      completed = totalSteps;
      bytesSaved = size;
      report(OfflinePackStage.done);
      return manifest;
    } catch (error) {
      await _deleteQuietly(temp);
      if (error is OfflinePackCancelled || error is OfflinePackException) {
        rethrow;
      }
      if (error is FileSystemException) {
        throw const OfflinePackException(
          'Could not save the pack. Free up some phone storage and try again.',
        );
      }
      throw const OfflinePackException(
        'Download failed. Check your internet and try again.',
      );
    } finally {
      _running = false;
      _cancelRequested = false;
    }
  }

  Future<T> _guardNetwork<T>(Future<T> Function() action, String message) async {
    try {
      return await action();
    } catch (_) {
      throw OfflinePackException('$message Check your internet and try again.');
    }
  }

  void _throwIfCancelled() {
    if (_cancelRequested) throw const OfflinePackCancelled();
  }

  // ---------------------------------------------------------------------
  // Reading the saved pack (works in airplane mode)
  // ---------------------------------------------------------------------

  Future<Directory?> packDirectory() async {
    if (kIsWeb) return null;
    final base = await _baseDirectory();
    final dir = Directory(_join(base.path, packFolderName));
    return await dir.exists() ? dir : null;
  }

  Future<OfflinePackManifest?> loadManifest() async {
    final json = await _readJson('manifest.json');
    if (json is! Map) return null;
    return OfflinePackManifest.fromJson(Map<String, dynamic>.from(json));
  }

  Future<List<Shelter>> loadShelters() async {
    final json = await _readJson('shelters.json');
    if (json is! List) return [];
    return json
        .whereType<Map>()
        .map((row) => Shelter.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<List<BlockedRoad>> loadBlockedRoads() async {
    final json = await _readJson('blocked_roads.json');
    if (json is! List) return [];
    return json
        .whereType<Map>()
        .map((row) => BlockedRoad.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<List<SafetyChecklistItem>> loadSafetyTips() async {
    final json = await _readJson('safety_tips.json');
    if (json is! List) return [];
    return json
        .whereType<Map>()
        .map((row) =>
            SafetyChecklistItem.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Raw topic JSON (same shape as assets/topics/*.json).
  Future<List<Map<String, dynamic>>> loadTopics() async {
    final json = await _readJson('topics.json');
    if (json is! List) return [];
    return json.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  /// The saved depth model file, or null if there is none.
  Future<File?> depthModelFile() async {
    final dir = await packDirectory();
    if (dir == null) return null;
    final file = File(_join(dir.path, 'model/$depthModelObject'));
    return await file.exists() ? file : null;
  }

  /// Current size of the saved pack on the phone, in bytes.
  Future<int> packSizeBytes() async {
    final dir = await packDirectory();
    return dir == null ? 0 : _folderSize(dir);
  }

  /// Deletes the saved pack. Returns the bytes freed.
  Future<int> deletePack() async {
    if (_running) {
      throw const OfflinePackException(
        'Wait for the download to finish or cancel it first.',
      );
    }
    final dir = await packDirectory();
    if (dir == null) return 0;
    final size = await _folderSize(dir);
    await dir.delete(recursive: true);
    return size;
  }

  Future<Object?> _readJson(String name) async {
    try {
      final dir = await packDirectory();
      if (dir == null) return null;
      final file = File(_join(dir.path, name));
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------
  // Defaults for content that ships with the app
  // ---------------------------------------------------------------------

  /// Every safety tip the app can show (all victim types, all depths),
  /// without duplicates.
  static List<Map<String, dynamic>> defaultSafetyTips() {
    final service = SafetyGuidanceService.instance;
    final byId = <String, SafetyChecklistItem>{};
    for (final depth in <GuidanceWaterDepth?>[
      null,
      ...GuidanceWaterDepth.values,
    ]) {
      final items = service.buildChecklist(
        victimTypes: VictimType.values.toSet(),
        waterDepth: depth,
      );
      for (final item in items) {
        byId[item.id] = item;
      }
    }
    return byId.values.map((item) => item.toJson()).toList();
  }

  /// Every topic file in assets/topics/.
  static Future<List<Map<String, dynamic>>> defaultTopics() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final paths = manifest
        .listAssets()
        .where((p) => p.startsWith('assets/topics/') && p.endsWith('.json'))
        .toList()
      ..sort();

    final topics = <Map<String, dynamic>>[];
    for (final path in paths) {
      try {
        final decoded = jsonDecode(await rootBundle.loadString(path));
        if (decoded is Map) topics.add(Map<String, dynamic>.from(decoded));
      } catch (_) {
        // Skip a broken topic file; the others are still saved.
      }
    }
    return topics;
  }

  /// The model file bundled in assets/ml/ (may be a 0-byte placeholder).
  static Future<Uint8List?> defaultBundledModel() async {
    try {
      final data = await rootBundle.load(DepthEstimator.modelAssetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      return null;
    }
  }

  /// A real TFLite model has the 'TFL3' identifier at bytes 4-7.
  static bool isValidTfliteModel(List<int> bytes) =>
      bytes.length >= 8 &&
      bytes[4] == 0x54 &&
      bytes[5] == 0x46 &&
      bytes[6] == 0x4C &&
      bytes[7] == 0x33;

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  static String _join(String folder, String relativePath) =>
      p.joinAll([folder, ...relativePath.split('/')]);

  static Future<int> _folderSize(Directory dir) async {
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// "12.3 MB" style text for the screen.
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// flutter_map tile provider that reads only from the saved pack.
/// Tiles outside the pack are shown as empty (transparent) squares.
class OfflinePackTileProvider extends TileProvider {
  OfflinePackTileProvider(this.packPath);

  final String packPath;

  static final Uint8List _transparentPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final file = File(p.join(
      packPath,
      'tiles',
      '${coordinates.z}',
      '${coordinates.x}',
      '${coordinates.y}.png',
    ));
    if (file.existsSync()) return FileImage(file);
    return MemoryImage(_transparentPng);
  }
}