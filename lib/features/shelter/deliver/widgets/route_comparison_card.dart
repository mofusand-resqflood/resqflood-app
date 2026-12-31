// ResQFlood | Shelter Manager | Deliver: Original and safe route
//
// RQF-420: compares the original (fastest) route with a safe alternative
// route that keeps away from flooded or impassable roads, for example
// "North Bypass". Shows distance and ETA for both. If no safe road route
// can be found, it falls back to the normal route and says so clearly.
//
// RQF-341: vehicle selector, flood caution badges and detours.
//
// Routes come from OsrmRouteService (shared with the First Responder
// approach route card, RQF-373). The public OSRM demo server is NOT for
// production; set your own server with --dart-define=OSRM_BASE_URL=...
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../models/road_status.dart';
import '../../../../services/osrm_route_service.dart';
import '../../../../widgets/flood_route_widgets.dart';

class RouteComparisonCard extends StatefulWidget {
  const RouteComparisonCard({
    super.key,
    required this.from,
    required this.to,
    this.avoidAreas = const [],
    this.fromLabel = 'Shelter',
    this.toLabel = 'Drop-off point',
    this.service,
  });

  /// Start of the delivery (usually the shelter or depot).
  final LatLng from;

  /// End of the delivery (drop-off point).
  final LatLng to;

  /// Flooded or impassable roads to keep away from. Build it from
  /// verified blocked roads with [AvoidArea.fromBlockedRoad].
  final List<AvoidArea> avoidAreas;

  final String fromLabel;
  final String toLabel;

  /// Injected in tests. Uses a normal [OsrmRouteService] when null.
  final OsrmRouteService? service;

  @override
  State<RouteComparisonCard> createState() => _RouteComparisonCardState();
}

class _RouteComparisonCardState extends State<RouteComparisonCard> {
  late OsrmRouteService _service;
  Future<RouteComparison>? _future;
  VehicleProfile _vehicle = VehicleProfile.light;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OsrmRouteService();
    _load();
  }

  @override
  void didUpdateWidget(covariant RouteComparisonCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.service != oldWidget.service) {
      _service = widget.service ?? OsrmRouteService();
    }
    final changed =
        widget.from != oldWidget.from ||
        widget.to != oldWidget.to ||
        !_sameAreas(widget.avoidAreas, oldWidget.avoidAreas) ||
        widget.service != oldWidget.service;
    if (changed) _load();
  }

  static bool _sameAreas(List<AvoidArea> a, List<AvoidArea> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!a[i].sameAs(b[i])) return false;
    }
    return true;
  }

  void _load() {
    setState(() {
      _future = _service.compareRoutes(
        widget.from,
        widget.to,
        avoid: widget.avoidAreas,
        vehicle: _vehicle,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      key: const Key('route_comparison_card'),
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<RouteComparison>(
          future: _future,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState != ConnectionState.done;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.alt_route),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Route comparison',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      key: const Key('route_comparison_refresh'),
                      tooltip: 'Refresh routes',
                      onPressed: loading ? null : _load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Text(
                  '${widget.fromLabel} to ${widget.toLabel}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                VehicleSelector(
                  value: _vehicle,
                  onChanged: (vehicle) {
                    _vehicle = vehicle;
                    _load();
                  },
                ),
                const SizedBox(height: 12),
                if (loading)
                  const Padding(
                    key: Key('route_comparison_loading'),
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError || !snapshot.hasData)
                  // compareRoutes never throws; this is only a safety net.
                  const Text(
                    'Routes could not be loaded. Tap refresh to try again.',
                    key: Key('route_comparison_error'),
                  )
                else
                  _ComparisonBody(result: snapshot.data!),
                if (_service.isDemoServer) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Routing: public OSRM demo server (testing only, '
                    'not for production). Map data © OpenStreetMap '
                    'contributors.',
                    key: const Key('route_comparison_demo_note'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ComparisonBody extends StatelessWidget {
  const _ComparisonBody({required this.result});

  final RouteComparison result;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final blockedNames = result.blockedOnOriginal
        .map((a) => a.label.isEmpty ? 'blocked road' : a.label)
        .join(', ');
    final blockedCount = result.blockedOnOriginal.length;

    final originalNote = blockedCount == 0
        ? 'No blocked roads on this route'
        : 'Passes $blockedCount blocked '
              '${blockedCount == 1 ? 'road' : 'roads'}: $blockedNames';

    final String safeNote;
    switch (result.status) {
      case SafeRouteStatus.originalIsSafe:
        safeNote = result.cautions.isEmpty
            ? 'Original route is clear. Use it.'
            : 'Open for ${result.vehicle.label}, but part of it is flooded. '
                  'Drive with care.';
      case SafeRouteStatus.alternativeFound:
        safeNote =
            'Avoids all roads closed to ${result.vehicle.label}. '
            '${_extraText(result)}';
      case SafeRouteStatus.fallback:
        safeNote =
            'No safe alternative found. Showing the normal route. '
            'Check the blocked roads before driving.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RouteRow(
          key: const Key('route_original'),
          title: 'Original route',
          route: result.original,
          icon: Icons.route,
          iconColor: blockedCount == 0 ? colors.primary : colors.error,
          note: originalNote,
          noteColor: blockedCount == 0 ? null : colors.error,
        ),
        const Divider(height: 24),
        _RouteRow(
          key: const Key('route_safe'),
          title: result.safeLabel,
          route: result.safe,
          icon: result.isFallback ? Icons.warning_amber : Icons.verified,
          iconColor: result.isFallback ? Colors.orange : Colors.green,
          note: safeNote,
          noteColor: result.isFallback ? Colors.orange.shade800 : null,
        ),
        FloodRouteNotes(comparison: result),
        if (result.original.isEstimate) ...[
          const SizedBox(height: 8),
          Text(
            'Offline or routing server not reachable: straight-line '
            'estimate only, not a road route.',
            key: const Key('route_estimate_note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  static String _extraText(RouteComparison r) {
    final km = r.extraMeters / 1000;
    final min = (r.extraSeconds / 60).round();
    final kmText = '${km >= 0 ? '+' : ''}${km.toStringAsFixed(1)} km';
    final minText = '${min >= 0 ? '+' : ''}$min min';
    return '$kmText, $minText vs original.';
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    super.key,
    required this.title,
    required this.route,
    required this.icon,
    required this.iconColor,
    required this.note,
    this.noteColor,
  });

  final String title;
  final ApproachRoute route;
  final IconData icon;
  final Color iconColor;
  final String note;
  final Color? noteColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: iconColor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                '${route.distanceLabel}  ·  ETA ${route.etaLabel}'
                '${route.isEstimate ? ' (estimate)' : ''}',
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(color: noteColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}