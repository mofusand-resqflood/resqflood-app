import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../models/live_eta.dart';

class LiveEtaMap extends StatefulWidget {
  const LiveEtaMap({super.key, required this.tracking, this.showTiles = true});

  final LiveEtaState tracking;
  final bool showTiles;

  @override
  State<LiveEtaMap> createState() => _LiveEtaMapState();
}

class _LiveEtaMapState extends State<LiveEtaMap> {
  final _controller = MapController();

  bool _ready = false;
  bool _fitQueued = false;
  bool _tileFailed = false;

  List<LatLng> get _points {
    final request = widget.tracking.request;
    final team = widget.tracking.team;

    return [
      if (request != null && request.hasCoordinates)
        LatLng(request.latitude!, request.longitude!),
      if (request != null && team != null && team.belongsTo(request))
        LatLng(team.latitude, team.longitude),
    ];
  }

  @override
  void didUpdateWidget(covariant LiveEtaMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    final old = oldWidget.tracking;
    final next = widget.tracking;

    if (!old.online && next.online) {
      _tileFailed = false;
    }

    if (old.request?.id != next.request?.id ||
        old.request?.latitude != next.request?.latitude ||
        old.request?.longitude != next.request?.longitude ||
        old.team?.latitude != next.team?.latitude ||
        old.team?.longitude != next.team?.longitude) {
      _queueFit();
    }
  }

  void _queueFit() {
    if (_fitQueued) return;
    _fitQueued = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitQueued = false;

      if (!mounted || !_ready) return;

      final points = _points;
      if (points.isEmpty) return;

      if (points.length == 1 || points.first == points.last) {
        _controller.move(points.first, 15);
      } else {
        _controller.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(points),
            padding: const EdgeInsets.fromLTRB(55, 95, 55, 45),
            maxZoom: 16,
          ),
        );
      }
    });

    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _openAttribution() async {
    try {
      if (await launchUrl(
        Uri.parse('https://www.openstreetmap.org/copyright'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Keep the map usable if this device has no browser installed.
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'OpenStreetMap attribution: '
            'openstreetmap.org/copyright',
          ),
        ),
      );
    }
  }

  Widget _marker(String label, IconData icon, Color color, Key key) =>
      Semantics(
        label: label,
        child: Icon(icon, key: key, size: 42, color: color),
      );

  @override
  Widget build(BuildContext context) {
    final data = widget.tracking;
    final request = data.request;
    final team = data.team;
    final points = _points;

    if (points.isEmpty) _ready = false;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 330,
            child: Stack(
              children: [
                if (points.isEmpty)
                  const ColoredBox(
                    color: Color(0xFFEAF0F4),
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Map coordinates are unavailable. '
                          'Any saved ETA is shown above.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  )
                else
                  FlutterMap(
                    mapController: _controller,
                    options: MapOptions(
                      initialCenter: points.first,
                      initialZoom: 14,
                      minZoom: 3,
                      maxZoom: 19,
                      backgroundColor: const Color(0xFFEAF0F4),
                      onMapReady: () {
                        _ready = true;
                        _queueFit();
                      },
                    ),
                    children: [
                      if (widget.showTiles && data.online)
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/'
                              '{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.resqflood_app',
                          maxNativeZoom: 19,
                          errorTileCallback: (_, error, stack) {
                            if (mounted && !_tileFailed) {
                              setState(() => _tileFailed = true);
                            }
                          },
                        ),
                      MarkerLayer(
                        markers: [
                          if (request != null && request.hasCoordinates)
                            Marker(
                              point: LatLng(
                                request.latitude!,
                                request.longitude!,
                              ),
                              width: 48,
                              height: 48,
                              child: _marker(
                                'Your SOS location',
                                Icons.person_pin_circle,
                                Colors.blue,
                                const Key('resident_eta_marker'),
                              ),
                            ),
                          if (request != null &&
                              team != null &&
                              team.belongsTo(request))
                            Marker(
                              point: LatLng(team.latitude, team.longitude),
                              width: 48,
                              height: 48,
                              child: _marker(
                                'Rescue team location',
                                Icons.directions_boat,
                                data.liveTeam ? Colors.green : Colors.grey,
                                const Key('team_eta_marker'),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Material(
                    elevation: 2,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.etaLabel,
                            key: const Key('live_eta_label'),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            data.statusLabel,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (points.isNotEmpty)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: IconButton.filledTonal(
                      tooltip: 'Show both locations',
                      onPressed: _queueFit,
                      icon: const Icon(Icons.center_focus_strong),
                    ),
                  ),
                Positioned(
                  left: 8,
                  right: 56,
                  bottom: 8,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Material(
                      color: Colors.white,
                      child: InkWell(
                        onTap: _openAttribution,
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Text(
                            '© OpenStreetMap contributors',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Text(
              'Blue: your SOS location. '
              'Green: team GPS. Grey: last-known team GPS.'
              '${request?.hasCoordinates == true ? '' : '\nYour SOS coordinates are unavailable.'}'
              '${data.online && !_tileFailed ? '' : '\nBase-map tiles are unavailable; saved ETA still works.'}',
            ),
          ),
          if (data.eta != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text('ETA last updated: ${data.eta!.at.toLocal()}'),
            ),
          if (data.eta?.approximate == true)
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(
                'Approximate straight-line estimate at 15 km/h. '
                'Not road-routed or flood-aware; '
                'follow official team updates.',
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _ready = false;
    _controller.dispose();
    super.dispose();
  }
}
