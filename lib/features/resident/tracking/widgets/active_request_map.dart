import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../services/team_location_service.dart';

class ActiveRequestMap extends StatelessWidget {
  const ActiveRequestMap({
    super.key,
    this.residentLatitude,
    this.residentLongitude,
    this.responderLocation,
    this.isResponderLoading = false,
    this.responderError = false,
  });

  final double? residentLatitude;
  final double? residentLongitude;
  final TeamLocationSnapshot? responderLocation;
  final bool isResponderLoading;
  final bool responderError;

  bool get _hasResidentLocation {
    if (residentLatitude == null || residentLongitude == null) {
      return false;
    }

    return residentLatitude! >= -90 &&
        residentLatitude! <= 90 &&
        residentLongitude! >= -180 &&
        residentLongitude! <= 180;
  }

  bool get _hasResponderLocation => responderLocation != null;

  @override
  Widget build(BuildContext context) {
    final hasResident = _hasResidentLocation;
    final hasResponder = _hasResponderLocation;

    if (!hasResident && !hasResponder) {
      return _emptyState(context);
    }

    final residentPoint = hasResident
        ? LatLng(residentLatitude!, residentLongitude!)
        : null;

    final responderPoint = hasResponder
        ? LatLng(responderLocation!.latitude, responderLocation!.longitude)
        : null;

    final center = residentPoint ?? responderPoint!;

    final markers = <Marker>[
      if (residentPoint != null)
        Marker(
          point: residentPoint,
          width: 90,
          height: 65,
          child: _MapMarker(icon: Icons.home, color: Colors.blue, label: 'You'),
        ),
      if (responderPoint != null)
        Marker(
          point: responderPoint,
          width: 100,
          height: 65,
          child: _MapMarker(
            icon: Icons.local_police,
            color: Colors.green,
            label: 'Rescue team',
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 280,
            child: FlutterMap(
              options: MapOptions(initialCenter: center, initialZoom: 14),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                ),
                MarkerLayer(markers: markers),
                RichAttributionWidget(
                  attributions: const [
                    TextSourceAttribution('© OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            if (hasResident)
              const _MapLegend(color: Colors.blue, label: 'Your location'),
            if (hasResponder)
              const _MapLegend(color: Colors.green, label: 'Rescue team'),
          ],
        ),
        const SizedBox(height: 8),
        if (isResponderLoading && !hasResponder)
          const Text('Checking for the rescue team location...'),
        if (responderError)
          const Text(
            'Live team location is temporarily unavailable.',
            style: TextStyle(color: Colors.deepOrange),
          ),
        if (hasResident && !hasResponder && !isResponderLoading)
          const Text(
            'Your location is shown. The rescue team has not shared '
            'a live location yet.',
          ),
        if (hasResponder && responderLocation!.recordedAt != null)
          Text(
            'Team location updated: '
            '${responderLocation!.recordedAt!.toLocal()}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }

  Widget _emptyState(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const Icon(Icons.location_off_outlined, size: 42),
          const SizedBox(height: 12),
          const Text(
            'Location unavailable',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'A map will appear when GPS coordinates are available '
            'from your device or the rescue team.',
            textAlign: TextAlign.center,
          ),
          if (isResponderLoading) ...[
            const SizedBox(height: 12),
            const CircularProgressIndicator(),
          ],
          if (responderError) ...[
            const SizedBox(height: 8),
            const Text(
              'Could not retrieve the latest team location.',
              style: TextStyle(color: Colors.deepOrange),
              textAlign: TextAlign.center,
            ),
          ],
        ],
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
        Icon(icon, color: color, size: 34),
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
