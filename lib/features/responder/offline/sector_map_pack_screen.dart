// ResQFlood | First Responder | Offline: Download sector map
//
// RQF-386: the responder downloads the offline map of their sector.
//
//  * The sector is the area around the responder's station (5, 10 or 15 km).
//    When the station has no map position, the phone's GPS is used and the
//    screen says so.
//  * Map tiles for zoom 10 to 15, shelters and road status are saved on the
//    phone, with progress shown. The download can be cancelled.
//  * The saved pack can be opened as an offline map (works in airplane mode)
//    and deleted.
//  * Map tiles come from Stadia Maps and need STADIA_API_KEY. Its offline
//    rules are listed in lib/services/sector_pack_service.dart.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../models/road_status.dart';
import '../../../models/shelter.dart';
import '../../../services/location_service.dart';
import '../../../services/sector_pack_service.dart';

class SectorMapPackScreen extends StatefulWidget {
  const SectorMapPackScreen({super.key, this.service, this.gpsReader});

  /// Tests pass a fake service. In the app this stays null.
  final SectorPackService? service;

  /// Tests pass a fake GPS reader. Returns (lat, lng) or null.
  final Future<(double, double)?> Function()? gpsReader;

  @override
  State<SectorMapPackScreen> createState() => _SectorMapPackScreenState();
}

class _SectorMapPackScreenState extends State<SectorMapPackScreen> {
  late final SectorPackService _service = widget.service ?? SectorPackService();

  // Station / sector.
  bool _loadingStation = true;
  String? _stationError;
  SectorStation? _station;
  SectorArea? _gpsArea;
  double _radiusKm = SectorPackService.defaultRadiusKm;

  // Saved pack.
  SectorPackManifest? _manifest;
  int _packBytes = 0;

  // Download.
  bool _downloading = false;
  bool _cancelRequested = false;
  SectorPackProgress? _progress;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _loadPack();
    _loadStation();
  }

  Future<void> _loadPack() async {
    try {
      final manifest = await _service.loadManifest();
      final bytes = manifest == null ? 0 : await _service.packSizeBytes();
      if (!mounted) return;
      setState(() {
        _manifest = manifest;
        _packBytes = bytes;
      });
    } catch (_) {
      // No pack or unreadable pack: the screen shows "No pack yet".
    }
  }

  Future<void> _loadStation() async {
    setState(() {
      _loadingStation = true;
      _stationError = null;
    });

    try {
      final station = await _service.loadMyStation();
      if (!mounted) return;

      if (station == null) {
        setState(() {
          _station = null;
          _stationError =
              'No station is set on your account. Ask the admin to set your '
              'station.';
          _loadingStation = false;
        });
        return;
      }

      SectorArea? gpsArea;
      if (!station.hasPosition) {
        final gps = await _readGps();
        if (gps != null) {
          gpsArea = SectorArea(
            stationId: station.id,
            stationName: station.name,
            centerLat: gps.$1,
            centerLng: gps.$2,
            radiusKm: _radiusKm,
            fromGps: true,
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _station = station;
        _gpsArea = gpsArea;
        _stationError = !station.hasPosition && gpsArea == null
            ? 'Your station has no map position and GPS is not available. '
                  'Turn on location and try again.'
            : null;
        _loadingStation = false;
      });
    } on SectorPackException catch (e) {
      if (!mounted) return;
      setState(() {
        _stationError = '${e.message} You need a connection to download.';
        _loadingStation = false;
      });
    }
  }

  Future<(double, double)?> _readGps() async {
    try {
      if (widget.gpsReader != null) return await widget.gpsReader!();
      final result = await LocationService().getCurrentLocation();
      final location = result.location;
      if (location == null) return null;
      return (location.latitude, location.longitude);
    } catch (_) {
      return null;
    }
  }

  /// The sector for the chosen radius, or null when it is not known yet.
  SectorArea? get _area {
    final station = _station;
    if (station == null) return null;
    if (station.hasPosition) {
      return SectorArea(
        stationId: station.id,
        stationName: station.name,
        centerLat: station.latitude!,
        centerLng: station.longitude!,
        radiusKm: _radiusKm,
      );
    }
    return _gpsArea?.withRadius(_radiusKm);
  }

  Future<void> _download() async {
    final area = _area;
    if (area == null || _downloading) return;

    setState(() {
      _downloading = true;
      _cancelRequested = false;
      _progress = null;
    });

    try {
      final manifest = await _service.download(
        area,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
        isCancelled: () => _cancelRequested,
      );
      final bytes = await _service.packSizeBytes();
      if (!mounted) return;
      setState(() {
        _manifest = manifest;
        _packBytes = bytes;
      });
      _message(
        manifest.failedTileCount == 0
            ? 'Sector map saved for offline use.'
            : 'Sector map saved. ${manifest.failedTileCount} map tiles could '
                  'not be downloaded.',
      );
    } on SectorPackCancelled {
      _message('Download cancelled. Your old pack was kept.');
    } on SectorPackException catch (e) {
      _message('${e.message} Your old pack was kept.');
    } catch (e, stack) {
      // Show the real reason so a problem can be found quickly.
      debugPrint('Sector pack download failed: $e\n$stack');
      _message(
        'The sector map could not be saved ($e). Your old pack was kept.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _confirmDelete() async {
    if (_deleting || _downloading) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete sector map?'),
        content: const Text(
          'The offline map tiles, shelters and road status will be removed '
          'from this phone. You can download them again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('sector_confirm_delete'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      final freed = await _service.deletePack();
      if (!mounted) return;
      setState(() {
        _manifest = null;
        _packBytes = 0;
      });
      _message(
        'Sector map deleted. ${SectorPackService.formatBytes(freed)} '
        'freed.',
      );
    } catch (_) {
      _message('The sector map could not be deleted. Please retry.');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _openOfflineMap() async {
    final manifest = _manifest;
    if (manifest == null) return;
    final tiles = await _service.loadTiles();
    final shelters = await _service.loadShelters();
    final roads = await _service.loadRoads();
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SectorOfflineMapView(
          manifest: manifest,
          tiles: tiles,
          shelters: shelters,
          roads: roads,
        ),
      ),
    );
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------------------------------------------------------------- build --

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Offline Sector Map')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _sectorCard(context),
            const SizedBox(height: 12),
            if (_downloading) _progressCard(context) else _downloadButton(),
            const SizedBox(height: 16),
            _savedPackCard(context),
            const SizedBox(height: 12),
            Text(
              'Map ${SectorPackService.attribution}. Saved maps are '
              'limited to 100 MB, as the tile provider asks.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectorCard(BuildContext context) {
    final theme = Theme.of(context);

    if (_loadingStation) {
      return const Card(
        child: ListTile(
          leading: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          title: Text('Loading your station...'),
        ),
      );
    }

    final area = _area;
    if (area == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _stationError ?? 'Your sector is not available.',
                key: const Key('sector_station_error'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('sector_station_retry'),
                onPressed: _loadStation,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final plan = SectorPackService.plan(area);
    final station = _station!;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('My sector', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              station.code.isEmpty
                  ? 'Station: ${station.name}'
                  : 'Station: ${station.name} (${station.code})',
              key: const Key('sector_station_name'),
            ),
            if (area.fromGps)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Your station has no map position, so your current GPS '
                  'position is used as the middle of the sector.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 12),
            const Text('Area around the station'),
            const SizedBox(height: 8),
            SegmentedButton<double>(
              key: const Key('sector_radius_choice'),
              segments: [
                for (final km in SectorPackService.radiusChoicesKm)
                  ButtonSegment<double>(
                    value: km,
                    label: Text('${km.toStringAsFixed(0)} km'),
                  ),
              ],
              selected: {_radiusKm},
              onSelectionChanged: _downloading
                  ? null
                  : (value) => setState(() => _radiusKm = value.first),
            ),
            const SizedBox(height: 12),
            Text(
              'Zoom ${plan.minZoom}-${plan.maxZoom}  •  '
              '${plan.tiles.length} map tiles  •  about '
              '${SectorPackService.formatBytes(plan.estimatedBytes)}',
              key: const Key('sector_plan_summary'),
            ),
            if (plan.detailTrimmed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Street detail (zoom 13-15) covers '
                  '${plan.detailRadiusKm.toStringAsFixed(1)} km around the '
                  'middle, because of the tile server limit.',
                  key: const Key('sector_detail_note'),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              'Also saved: shelters and road status in this area.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _downloadButton() {
    final hasKey = _service.hasTileKey;
    final canDownload = hasKey && _area != null && !_deleting;
    final button = FilledButton.icon(
      key: const Key('sector_download_button'),
      onPressed: canDownload ? _download : null,
      icon: const Icon(Icons.download),
      label: Text(
        _manifest == null ? 'Download sector map' : 'Update sector map',
      ),
    );
    if (hasKey) return button;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button,
        const SizedBox(height: 4),
        const Text(
          'No map key. Start the app with --dart-define=STADIA_API_KEY=...',
          key: Key('sector_no_key'),
        ),
      ],
    );
  }

  Widget _progressCard(BuildContext context) {
    final progress = _progress;
    final label = progress == null
        ? 'Starting...'
        : progress.step == 'Map tiles'
        ? 'Map tiles ${progress.tilesDone} of ${progress.tilesTotal}'
        : progress.step;

    return Card(
      key: const Key('sector_progress_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Downloading...  $label'),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              key: const Key('sector_progress_bar'),
              value: progress?.fraction,
            ),
            const SizedBox(height: 4),
            Text(
              progress == null
                  ? ''
                  : '${(progress.fraction * 100).toStringAsFixed(0)}%',
              textAlign: TextAlign.end,
            ),
            TextButton(
              key: const Key('sector_cancel_button'),
              onPressed: _cancelRequested
                  ? null
                  : () => setState(() => _cancelRequested = true),
              child: Text(_cancelRequested ? 'Cancelling...' : 'Cancel'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _savedPackCard(BuildContext context) {
    final manifest = _manifest;
    final theme = Theme.of(context);

    if (manifest == null) {
      return const Card(
        child: ListTile(
          key: Key('sector_no_pack'),
          leading: Icon(Icons.map_outlined),
          title: Text('No sector map on this phone yet'),
          subtitle: Text('Download it while you have a connection.'),
        ),
      );
    }

    final saved = manifest.downloadedAt;
    final savedText =
        '${saved.day.toString().padLeft(2, '0')}/'
        '${saved.month.toString().padLeft(2, '0')}/${saved.year} '
        '${saved.hour.toString().padLeft(2, '0')}:'
        '${saved.minute.toString().padLeft(2, '0')}';

    return Card(
      key: const Key('sector_saved_pack'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Saved on this phone', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '${manifest.area.stationName}  •  '
              '${manifest.area.radiusKm.toStringAsFixed(0)} km',
            ),
            Text('Saved $savedText'),
            if (manifest.tilesExpired(DateTime.now()))
              Text(
                'Map tiles are out of date. Update when you have a connection.',
                key: const Key('sector_tiles_expired'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            Text(
              '${manifest.tileCount} map tiles  •  '
              '${manifest.shelterCount} shelters  •  '
              '${manifest.roadCount} road reports',
              key: const Key('sector_saved_counts'),
            ),
            Text('Size ${SectorPackService.formatBytes(_packBytes)}'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('sector_open_map_button'),
              onPressed: _downloading || _deleting ? null : _openOfflineMap,
              icon: const Icon(Icons.map),
              label: const Text('Open offline map'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              key: const Key('sector_delete_button'),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              onPressed: _downloading || _deleting ? null : _confirmDelete,
              icon: const Icon(Icons.delete_outline),
              label: Text(_deleting ? 'Deleting...' : 'Delete sector map'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The saved sector map. Reads tiles only from the phone, so it works in
/// airplane mode.
class SectorOfflineMapView extends StatelessWidget {
  const SectorOfflineMapView({
    super.key,
    required this.manifest,
    required this.tiles,
    required this.shelters,
    required this.roads,
  });

  final SectorPackManifest manifest;
  final Map<SectorTile, Uint8List> tiles;
  final List<Shelter> shelters;
  final List<RoadStatus> roads;

  static Color shelterColor(String status) => switch (status) {
    'open' => Colors.green.shade700,
    'nearly_full' => Colors.orange.shade700,
    'full' => Colors.red.shade700,
    _ => Colors.grey.shade600,
  };

  void _showInfo(BuildContext context, String title, String body) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(body),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final area = manifest.area;
    final bounds = LatLngBounds(
      LatLng(area.south, area.west),
      LatLng(area.north, area.east),
    );

    return Scaffold(
      appBar: AppBar(title: Text('Offline map: ${area.stationName}')),
      body: FlutterMap(
        key: const Key('sector_offline_map'),
        options: MapOptions(
          initialCenter: LatLng(area.centerLat, area.centerLng),
          initialZoom: 13,
          minZoom: manifest.minZoom.toDouble(),
          maxZoom: manifest.maxZoom.toDouble(),
          cameraConstraint: CameraConstraint.containCenter(bounds: bounds),
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
          ),
        ),
        children: [
          // Tiles come from the saved pack only. Missing tiles stay blank.
          TileLayer(
            tileProvider: SavedTileProvider(tiles),
            minNativeZoom: manifest.minZoom,
            maxNativeZoom: manifest.maxZoom,
          ),
          MarkerLayer(
            markers: [
              for (final road in roads)
                Marker(
                  key: ValueKey('sector-road-${road.id}'),
                  point: LatLng(road.latitude, road.longitude),
                  width: 32,
                  height: 32,
                  child: GestureDetector(
                    onTap: () => _showInfo(
                      context,
                      road.roadName,
                      '${road.isImpassable ? 'IMPASSABLE' : 'PASSABLE'}'
                      '  •  ${road.isVerified ? 'Verified' : 'Pending'}\n'
                      'Water: ${road.waterLevel}  •  '
                      'Obstacle: ${road.obstacle}'
                      '${road.note.isEmpty ? '' : '\n${road.note}'}',
                    ),
                    child: Icon(
                      Icons.warning_rounded,
                      color: road.isImpassable
                          ? Colors.red.shade700
                          : Colors.amber.shade800,
                      size: 30,
                    ),
                  ),
                ),
              for (final shelter in shelters)
                Marker(
                  key: ValueKey('sector-shelter-${shelter.id}'),
                  point: LatLng(shelter.latitude, shelter.longitude),
                  width: 32,
                  height: 32,
                  child: GestureDetector(
                    onTap: () => _showInfo(
                      context,
                      shelter.name,
                      '${shelter.address}\n'
                      'Status: ${shelter.status}  •  '
                      '${shelter.currentOccupancy}/${shelter.capacity} people',
                    ),
                    child: Icon(
                      Icons.house_rounded,
                      color: shelterColor(shelter.status),
                      size: 30,
                    ),
                  ),
                ),
              Marker(
                point: LatLng(area.centerLat, area.centerLng),
                width: 28,
                height: 28,
                child: const Icon(
                  Icons.location_on,
                  color: Colors.indigo,
                  size: 26,
                ),
              ),
            ],
          ),
          const SimpleAttributionWidget(
            source: Text('Stadia Maps, OpenMapTiles, OpenStreetMap'),
          ),
        ],
      ),
    );
  }
}

/// Draws tiles from the saved pack. It never uses the network.
class SavedTileProvider extends TileProvider {
  SavedTileProvider(this.tiles);

  final Map<SectorTile, Uint8List> tiles;

  /// A see-through 1x1 image for places outside the saved area.
  static final Uint8List _blank = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final tile = SectorTile(coordinates.z, coordinates.x, coordinates.y);
    return MemoryImage(tiles[tile] ?? _blank);
  }
}
