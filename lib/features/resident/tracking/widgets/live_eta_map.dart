import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/last_updated_label.dart';
import '../../../../models/sos_request.dart';
import '../../../../services/team_location_service.dart';
import '../../../../services/tracking_service.dart';

/// RQF-315: Live ETA map for the resident.
///
/// Shows the resident's location, the rescue team's location (flutter_map
/// markers) and the ETA text on top of the map. When live updates are not
/// available it shows the last-known ETA, and it handles a missing team
/// location without hiding the resident's own location.
class LiveEtaMap extends StatefulWidget {
  const LiveEtaMap({
    super.key,
    required this.request,
    this.teamLocation,
    this.teamIsLive = true,
    this.isTeamLoading = false,
    this.showTiles = true,
    this.now,
  });

  /// Active request (may be the cached copy when offline).
  final SosRequest request;

  /// Latest team location, or null when the team is not broadcasting.
  final TeamLocationSnapshot? teamLocation;

  /// False when the team location stream is offline.
  final bool teamIsLive;

  /// True until the first team location result arrives.
  final bool isTeamLoading;

  /// Widget tests set this to false so no map tiles are downloaded.
  final bool showTiles;

  /// Clock used for "last seen" text. Tests can pass a fixed time.
  final DateTime? now;

  static const Set<String> teamAssignedStatuses = {
    'assigned',
    'on_the_way',
    'on_scene',
    'transporting',
  };

  @override
  State<LiveEtaMap> createState() => _LiveEtaMapState();
}

class _LiveEtaMapState extends State<LiveEtaMap> {
  final MapController _mapController = MapController();
  bool _mapReady = false;

  LatLng? get _residentPoint {
    final lat = widget.request.latitude;
    final lng = widget.request.longitude;

    if (lat == null || lng == null) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;

    return LatLng(lat, lng);
  }

  LatLng? get _teamPoint {
    final team = widget.teamLocation;
    if (team == null) return null;
    return LatLng(team.latitude, team.longitude);
  }

  List<LatLng> get _points {
    final resident = _residentPoint;
    final team = _teamPoint;
    return [?resident, ?team];
  }

  bool get _isOffline => widget.request.isCached || !widget.teamIsLive;

  @override
  void didUpdateWidget(covariant LiveEtaMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Re-fit the camera only when a marker appears or disappears,
    // so normal team movement does not reset the resident's panning.
    final hadTeam = oldWidget.teamLocation != null;
    final hasTeam = widget.teamLocation != null;
    final hadResident =
        oldWidget.request.latitude != null &&
        oldWidget.request.longitude != null;
    final hasResident = _residentPoint != null;

    if (hadTeam != hasTeam || hadResident != hasResident) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
    }
  }

  void _fitCamera() {
    if (!mounted || !_mapReady) return;

    final points = _points;
    if (points.isEmpty) return;

    if (points.length == 1) {
      _mapController.move(points.first, 15);
      return;
    }

    _mapController.fitCamera(_cameraFit(points));
  }

  CameraFit _cameraFit(List<LatLng> points) {
    return CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(points),
      padding: const EdgeInsets.fromLTRB(48, 90, 48, 48),
      maxZoom: 16,
    );
  }

  @override
  Widget build(BuildContext context) {
    final eta = TrackingService.resolveEta(widget.request, widget.teamLocation);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 300,
            child: Stack(
              children: [
                Positioned.fill(
                  child: _points.isEmpty ? _noLocationState(context) : _map(),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: _EtaBanner(
                    key: const ValueKey('live-eta-banner'),
                    etaText: _etaText(eta),
                    detail: _etaDetail(eta),
                    isOffline: _isOffline,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            if (_residentPoint != null)
              const _MapLegend(color: Colors.blue, label: 'Your location'),
            if (_teamPoint != null)
              const _MapLegend(color: Colors.green, label: 'Rescue team'),
          ],
        ),
        const SizedBox(height: 6),
        ..._statusMessages(context),
      ],
    );
  }

  Widget _map() {
    final points = _points;
    final residentPoint = _residentPoint;
    final teamPoint = _teamPoint;

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: points.first,
        initialZoom: 15,
        initialCameraFit: points.length > 1 ? _cameraFit(points) : null,
        onMapReady: () => _mapReady = true,
      ),
      children: [
        if (widget.showTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.mofusand.resqflood',
          ),
        MarkerLayer(
          markers: [
            if (residentPoint != null)
              Marker(
                key: const ValueKey('resident-marker'),
                point: residentPoint,
                width: 90,
                height: 66,
                child: const _MapMarker(
                  icon: Icons.home,
                  color: Colors.blue,
                  label: 'You',
                ),
              ),
            if (teamPoint != null)
              Marker(
                key: const ValueKey('team-marker'),
                point: teamPoint,
                width: 100,
                height: 66,
                child: const _MapMarker(
                  icon: Icons.directions_boat,
                  color: Colors.green,
                  label: 'Rescue team',
                ),
              ),
          ],
        ),
        if (widget.showTiles)
          const RichAttributionWidget(
            attributions: [
              TextSourceAttribution('© OpenStreetMap contributors'),
            ],
          ),
      ],
    );
  }

  Widget _noLocationState(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(24, 90, 24, 24),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.location_off_outlined, size: 40),
          SizedBox(height: 8),
          Text(
            'Map not available',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 4),
          Text(
            'The map appears when your GPS location or the rescue '
            'team location is available.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String _etaText(LiveEta eta) {
    if (!eta.isAvailable) return 'ETA not available yet';

    final minutes = eta.minutes!;
    final value = minutes == 0 ? 'less than 1 min' : '$minutes min';

    if (_isOffline) return 'Last-known ETA: $value';
    if (eta.isEstimate) return 'ETA: about $value';
    return 'ETA: $value';
  }

  String? _etaDetail(LiveEta eta) {
    if (_isOffline) {
      final savedAt =
          widget.request.lastConfirmedAt ??
          widget.request.updatedAt ??
          widget.teamLocation?.recordedAt;

      return savedAt == null
          ? 'Offline. Showing the last saved information.'
          // RQF-450: the same relative time as on the other cards.
          : 'Offline. Last updated '
                '${relativeTime(savedAt, now: widget.now)} '
                '(${_clock(savedAt)}).';
    }

    if (eta.isEstimate) {
      return 'Estimated from distance. The team will confirm.';
    }

    return null;
  }

  List<Widget> _statusMessages(BuildContext context) {
    final messages = <Widget>[];
    final team = widget.teamLocation;
    final status = widget.request.status;

    if (team == null) {
      if (widget.isTeamLoading) {
        messages.add(const Text('Checking for the rescue team location...'));
      } else if (!LiveEtaMap.teamAssignedStatuses.contains(status)) {
        messages.add(
          const Text(
            'A rescue team has not been assigned yet. '
            'The team appears on the map once assigned.',
            key: ValueKey('team-not-assigned'),
          ),
        );
      } else {
        messages.add(
          Text(
            _residentPoint == null
                ? 'Rescue team location is not available yet.'
                : 'Rescue team location is not available yet. '
                      'Your location is shown.',
            key: const ValueKey('team-location-missing'),
          ),
        );
      }
    } else if (team.recordedAt != null) {
      final now = widget.now ?? DateTime.now();
      final age = now.difference(team.recordedAt!.toLocal());
      final isStale = age > TrackingService.staleTeamLocationAfter;

      messages.add(
        Text(
          isStale
              ? 'Team location last seen ${_clock(team.recordedAt!)}.'
              : 'Team location updated ${_clock(team.recordedAt!)}.',
          style: TextStyle(
            fontSize: 12,
            color: isStale ? Colors.deepOrange : null,
          ),
        ),
      );
    }

    if (_residentPoint == null) {
      messages.add(
        const Text(
          'Your GPS location is not available on this request.',
          style: TextStyle(fontSize: 12),
        ),
      );
    }

    return messages;
  }

  String _clock(DateTime time) {
    final local = time.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

class _EtaBanner extends StatelessWidget {
  const _EtaBanner({
    super.key,
    required this.etaText,
    required this.detail,
    required this.isOffline,
  });

  final String etaText;
  final String? detail;
  final bool isOffline;

  @override
  Widget build(BuildContext context) {
    final color = isOffline ? Colors.deepOrange : Colors.green.shade700;

    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(10),
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(isOffline ? Icons.cloud_off : Icons.access_time, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    etaText,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (detail != null)
                    Text(detail!, style: TextStyle(fontSize: 12, color: color)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapMarker extends StatelessWidget {
  const _MapMarker({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 32),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}

class _MapLegend extends StatelessWidget {
  const _MapLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.location_on, color: color, size: 18),
        const SizedBox(width: 4),
        Text(label),
      ],
    );
  }
}
