// ResQFlood | Resident | Offline: Download My Area (RQF-332)
//
// Lets the resident save their area for offline use: map tiles, shelter
// list, blocked roads, safety tips, emergency topics and the depth model.
// Shows progress and size while downloading, shows what is saved, opens an
// offline map preview, and deletes the saved area.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../models/blocked_road.dart';
import '../../../models/shelter.dart';
import '../../../services/location_service.dart';
import '../../../services/offline_pack_service.dart';

class DownloadMyAreaScreen extends StatefulWidget {
  const DownloadMyAreaScreen({
    super.key,
    this.service,
    this.locate,
  });

  /// Injected in tests. Defaults to [OfflinePackService.instance].
  final OfflinePackService? service;

  /// Returns the resident's position, or null. Injected in tests.
  final Future<LatLng?> Function()? locate;

  @override
  State<DownloadMyAreaScreen> createState() => _DownloadMyAreaScreenState();
}

class _DownloadMyAreaScreenState extends State<DownloadMyAreaScreen> {
  /// Used when the phone location is not available (same default as the
  /// Nearby screen).
  static const LatLng defaultCenter = LatLng(3.0738, 101.5183);
  static const List<double> radiusOptions = [2, 5, 10];

  OfflinePackService get _service =>
      widget.service ?? OfflinePackService.instance;

  bool _loading = true;
  bool _locating = false;
  bool _deleting = false;
  bool _downloading = false;
  bool _showPreview = false;

  OfflinePackManifest? _manifest;
  String? _packPath;
  List<Shelter> _savedShelters = const [];
  List<BlockedRoad> _savedRoads = const [];

  LatLng _center = defaultCenter;
  bool _usingDefaultCenter = true;
  double _radiusKm = 5;

  OfflinePackProgress? _progress;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _loadSavedPack();
    _useMyLocation();
  }

  @override
  void dispose() {
    if (_downloading) _service.cancel();
    super.dispose();
  }

  // -------------------------------------------------------------------
  // Data
  // -------------------------------------------------------------------

  Future<void> _loadSavedPack() async {
    final manifest = await _service.loadManifest();
    final dir = await _service.packDirectory();
    final shelters =
        manifest == null ? <Shelter>[] : await _service.loadShelters();
    final roads =
        manifest == null ? <BlockedRoad>[] : await _service.loadBlockedRoads();
    if (!mounted) return;
    setState(() {
      _manifest = manifest;
      _packPath = dir?.path;
      _savedShelters = shelters;
      _savedRoads = roads;
      _loading = false;
      if (manifest == null) _showPreview = false;
    });
  }

  Future<LatLng?> _defaultLocate() async {
    final result = await LocationService().getCurrentLocation();
    final location = result.location;
    if (location == null) return null;
    return LatLng(location.latitude, location.longitude);
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    LatLng? position;
    try {
      position = await (widget.locate ?? _defaultLocate)();
    } catch (_) {
      position = null;
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (position != null) {
        _center = position;
        _usingDefaultCenter = false;
      } else {
        _usingDefaultCenter = true;
        _notice = 'Location is off, so the default area (Shah Alam) is '
            'selected. Turn on location and tap "Use my location".';
      }
    });
  }

  OfflineArea get _selectedArea => OfflineArea(
        center: _center,
        radiusKm: _radiusKm,
        label: _usingDefaultCenter
            ? 'Shah Alam (default)'
            : 'My location (${_center.latitude.toStringAsFixed(4)}, '
                '${_center.longitude.toStringAsFixed(4)})',
      );

  Future<void> _startDownload() async {
    final plan = _service.planFor(_selectedArea);
    setState(() {
      _downloading = true;
      _error = null;
      _notice = null;
      _showPreview = false;
      _progress = null;
    });

    try {
      final manifest = await _service.download(
        plan,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      setState(() {
        _notice = 'Area saved (${OfflinePackService.formatBytes(
          manifest.totalBytes,
        )}). You can now use it without internet.';
      });
    } on OfflinePackCancelled {
      if (!mounted) return;
      setState(() => _notice = 'Download cancelled. Nothing was changed.');
    } on OfflinePackException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _progress = null;
        });
        await _loadSavedPack();
      }
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete downloaded area?'),
        content: const Text(
          'The saved map, shelter list, blocked roads, safety tips, topics '
          'and depth model will be removed from this phone. You can download '
          'them again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('downloadAreaConfirmDelete'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _deleting = true;
      _error = null;
      _notice = null;
    });
    try {
      final freed = await _service.deletePack();
      if (!mounted) return;
      setState(() => _notice =
          'Downloaded area deleted. ${OfflinePackService.formatBytes(freed)} '
          'freed.');
    } on OfflinePackException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not delete the area. Try again.');
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
      await _loadSavedPack();
    }
  }

  // -------------------------------------------------------------------
  // UI
  // -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Download my area')),
      body: kIsWeb
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Offline download is only available in the phone app.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Save your area so ResQFlood still helps when there '
                        'is no internet: the map, shelters, blocked roads, '
                        'safety tips and the water depth model.',
                      ),
                      const SizedBox(height: 12),
                      if (_error != null) _message(_error!, isError: true),
                      if (_notice != null) _message(_notice!),
                      if (_downloading) _progressCard(),
                      if (_manifest != null && !_downloading) _savedCard(),
                      if (!_downloading) _chooseAreaCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _message(String text, {bool isError = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: Key(isError ? 'downloadAreaError' : 'downloadAreaNotice'),
      color: isError ? scheme.errorContainer : scheme.secondaryContainer,
      child: ListTile(
        leading: Icon(isError ? Icons.error_outline : Icons.info_outline),
        title: Text(text),
      ),
    );
  }

  Widget _progressCard() {
    final progress = _progress;
    final fraction = progress?.fraction ?? 0;
    final percent = (fraction * 100).round();
    return Card(
      key: const Key('downloadAreaProgressCard'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              progress?.stage.label ?? 'Preparing',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              key: const Key('downloadAreaProgressBar'),
              value: progress == null ? null : fraction,
              minHeight: 8,
            ),
            const SizedBox(height: 8),
            Text(
              '$percent% · '
              '${OfflinePackService.formatBytes(progress?.bytesSaved ?? 0)} '
              'saved',
              key: const Key('downloadAreaProgressText'),
            ),
            if (progress != null && progress.tilesTotal > 0)
              Text('Map tiles: ${progress.tilesDone} / ${progress.tilesTotal}'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('downloadAreaCancelButton'),
              onPressed: _service.cancel,
              icon: const Icon(Icons.close),
              label: const Text('Cancel download'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _savedCard() {
    final manifest = _manifest!;
    final theme = Theme.of(context);
    final saved = MaterialLocalizations.of(context);
    final date =
        '${saved.formatMediumDate(manifest.createdAt)} '
        '${saved.formatTimeOfDay(TimeOfDay.fromDateTime(manifest.createdAt))}';

    final String modelText;
    switch (manifest.depthModelSource) {
      case DepthModelSource.server:
      case DepthModelSource.bundled:
        modelText = manifest.depthModelValid
            ? 'Saved (${OfflinePackService.formatBytes(manifest.depthModelBytes)})'
            : 'Saved, but it is a placeholder. You will pick the water depth '
                'by hand.';
      case DepthModelSource.missing:
        modelText = 'Not available. You will pick the water depth by hand.';
    }

    return Card(
      key: const Key('downloadAreaSavedCard'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.offline_pin, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Downloaded area',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  OfflinePackService.formatBytes(manifest.totalBytes),
                  key: const Key('downloadAreaSavedSize'),
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${manifest.area.label}, '
              '${manifest.area.radiusKm.toStringAsFixed(0)} km around',
            ),
            Text('Saved on $date', style: theme.textTheme.bodySmall),
            const Divider(height: 24),
            _savedRow(
              Icons.map_outlined,
              'Map',
              '${manifest.tileCount} tiles (zoom '
                  '${manifest.minZoom}-${manifest.maxZoom})'
                  '${manifest.failedTileCount > 0 ? ', ${manifest.failedTileCount} missing' : ''}',
            ),
            _savedRow(
              Icons.home_work_outlined,
              'Shelters',
              '${manifest.shelterCount}',
            ),
            _savedRow(
              Icons.block,
              'Blocked roads',
              '${manifest.blockedRoadCount}',
            ),
            _savedRow(
              Icons.health_and_safety_outlined,
              'Safety tips',
              '${manifest.safetyTipCount}',
            ),
            _savedRow(
              Icons.menu_book_outlined,
              'Emergency topics',
              '${manifest.topicCount}',
            ),
            _savedRow(Icons.water, 'Depth model', modelText),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('downloadAreaPreviewButton'),
                  onPressed: () =>
                      setState(() => _showPreview = !_showPreview),
                  icon: Icon(_showPreview ? Icons.expand_less : Icons.map),
                  label: Text(
                    _showPreview ? 'Hide offline map' : 'Show offline map',
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('downloadAreaDeleteButton'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: _deleting ? null : _confirmDelete,
                  icon: _deleting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_outline),
                  label: const Text('Delete downloaded area'),
                ),
              ],
            ),
            if (_showPreview && _packPath != null) ...[
              const SizedBox(height: 12),
              _offlineMap(manifest),
              const SizedBox(height: 8),
              _savedLists(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _savedRow(IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          SizedBox(width: 120, child: Text(title)),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _offlineMap(OfflinePackManifest manifest) {
    final area = manifest.area;
    return SizedBox(
      key: const Key('downloadAreaOfflineMap'),
      height: 280,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FlutterMap(
          options: MapOptions(
            initialCenter: area.center,
            initialZoom: manifest.maxZoom > manifest.minZoom
                ? (manifest.maxZoom - 1).toDouble()
                : manifest.maxZoom.toDouble(),
            minZoom: manifest.minZoom.toDouble(),
            maxZoom: manifest.maxZoom.toDouble(),
            cameraConstraint: CameraConstraint.contain(bounds: area.bounds),
          ),
          children: [
            TileLayer(
              urlTemplate: OfflinePackService.tileUrlTemplate,
              userAgentPackageName: 'com.mofusand.resqflood',
              tileProvider: OfflinePackTileProvider(_packPath!),
            ),
            CircleLayer(
              circles: [
                CircleMarker(
                  point: area.center,
                  radius: area.radiusKm * 1000,
                  useRadiusInMeter: true,
                  color: Colors.blue.withValues(alpha: 0.05),
                  borderColor: Colors.blue,
                  borderStrokeWidth: 2,
                ),
              ],
            ),
            MarkerLayer(
              markers: [
                for (final shelter in _savedShelters)
                  Marker(
                    point: LatLng(shelter.latitude, shelter.longitude),
                    width: 32,
                    height: 32,
                    child: const Icon(Icons.home, color: Colors.green),
                  ),
                for (final road in _savedRoads)
                  Marker(
                    point: LatLng(road.latitude, road.longitude),
                    width: 32,
                    height: 32,
                    child: const Icon(Icons.block, color: Colors.red),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _savedLists() {
    return Column(
      children: [
        ExpansionTile(
          key: const Key('downloadAreaShelterList'),
          leading: const Icon(Icons.home, color: Colors.green),
          title: Text('Saved shelters (${_savedShelters.length})'),
          children: _savedShelters.isEmpty
              ? const [ListTile(title: Text('No shelters in this area.'))]
              : [
                  for (final shelter in _savedShelters)
                    ListTile(
                      dense: true,
                      title: Text(shelter.name),
                      subtitle: Text(
                        '${shelter.address}\n'
                        '${shelter.freePlaces} free places · ${shelter.status} '
                        '(when saved)',
                      ),
                      isThreeLine: true,
                    ),
                ],
        ),
        ExpansionTile(
          key: const Key('downloadAreaRoadList'),
          leading: const Icon(Icons.block, color: Colors.red),
          title: Text('Saved blocked roads (${_savedRoads.length})'),
          children: _savedRoads.isEmpty
              ? const [ListTile(title: Text('No blocked roads in this area.'))]
              : [
                  for (final road in _savedRoads)
                    ListTile(
                      dense: true,
                      title: Text(road.roadName),
                      subtitle: road.note.isEmpty ? null : Text(road.note),
                    ),
                ],
        ),
      ],
    );
  }

  Widget _chooseAreaCard() {
    final plan = _service.planFor(_selectedArea);
    final theme = Theme.of(context);
    return Card(
      key: const Key('downloadAreaChooseCard'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _manifest == null ? 'Choose your area' : 'Download a new area',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.my_location, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _locating ? 'Finding your location...' : _selectedArea.label,
                    key: const Key('downloadAreaCenterText'),
                  ),
                ),
                TextButton(
                  key: const Key('downloadAreaUseLocation'),
                  onPressed: _locating ? null : _useMyLocation,
                  child: const Text('Use my location'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('How far around?'),
            const SizedBox(height: 8),
            SegmentedButton<double>(
              key: const Key('downloadAreaRadius'),
              segments: [
                for (final km in radiusOptions)
                  ButtonSegment<double>(
                    value: km,
                    label: Text('${km.toStringAsFixed(0)} km'),
                  ),
              ],
              selected: {_radiusKm},
              onSelectionChanged: (value) =>
                  setState(() => _radiusKm = value.first),
            ),
            const SizedBox(height: 12),
            Text(
              'About ${plan.tiles.length} map tiles (zoom '
              '${plan.minZoom}-${plan.maxZoom}), about '
              '${OfflinePackService.formatBytes(plan.estimatedBytes)}.',
              key: const Key('downloadAreaEstimate'),
            ),
            if (plan.maxZoom < OfflinePackService.defaultMaxZoom)
              Text(
                'This area is large, so the most detailed map zoom is left '
                'out to keep the download small.',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('downloadAreaStartButton'),
                onPressed: _locating || _deleting ? null : _startDownload,
                icon: const Icon(Icons.download),
                label: Text(
                  _manifest == null
                      ? 'Download area'
                      : 'Download and replace saved area',
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Use Wi-Fi if you can. Map data © OpenStreetMap contributors.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}