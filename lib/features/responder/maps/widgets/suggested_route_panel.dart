// ResQFlood | First Responder | Maps: Route avoiding impassable roads (RQF-376)
// RQF-341: vehicle selector, flood caution badges and detours.
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../models/road_status.dart';
import '../../../../services/osrm_route_service.dart';
import '../../../../widgets/flood_route_widgets.dart';

/// Destination type for responder routing.
enum RouteDestinationType { victim, pps }

/// A victim (open SOS case) the responder can route to.
class RouteVictim {
  const RouteVictim({
    required this.id,
    required this.label,
    required this.position,
  });

  final String id;
  final String label;
  final LatLng position;
}

/// Panel that compares the normal fastest route with a safe route that
/// avoids impassable roads, displays distance and ETA, and falls back to
/// the normal route when avoidance fails.
class SuggestedRoutePanel extends StatefulWidget {
  const SuggestedRoutePanel({
    super.key,
    required this.origin,
    this.victims = const [],
    this.ppsDestination,
    this.ppsLabel = 'Nearest PPS',
    this.avoidAreas = const [],
    this.routeService,
    this.onRouteChanged,
    this.onClose,
  });

  /// The responder's GPS position. Null until the phone has one.
  final LatLng? origin;

  /// Open cases, most urgent first. The responder picks one.
  final List<RouteVictim> victims;
  final LatLng? ppsDestination;
  final String ppsLabel;

  /// Flooded and blocked roads. The chosen vehicle decides which of them the
  /// route keeps away from.
  final List<AvoidArea> avoidAreas;
  final OsrmRouteService? routeService;
  final ValueChanged<RouteComparison?>? onRouteChanged;
  final VoidCallback? onClose;

  @override
  State<SuggestedRoutePanel> createState() => _SuggestedRoutePanelState();
}

class _SuggestedRoutePanelState extends State<SuggestedRoutePanel> {
  /// The route is asked again only after the responder moves this far, so
  /// the server is not called on every GPS update.
  static const double _rerouteMeters = 100;

  late final OsrmRouteService _service;
  RouteDestinationType? _chosenType;
  String? _chosenVictimId;
  RouteComparison? _comparison;
  bool _loading = false;
  bool _showAvoidList = false;
  VehicleProfile _vehicle = VehicleProfile.light;

  LatLng? _routedOrigin;
  LatLng? _routedDestination;
  VehicleProfile? _routedVehicle;
  List<AvoidArea> _routedAvoid = const [];
  int _requestId = 0;

  RouteDestinationType get _type =>
      _chosenType ??
      (widget.victims.isNotEmpty
          ? RouteDestinationType.victim
          : RouteDestinationType.pps);

  RouteVictim? get _victim {
    for (final v in widget.victims) {
      if (v.id == _chosenVictimId) return v;
    }
    return widget.victims.isEmpty ? null : widget.victims.first;
  }

  List<AvoidArea> get _closedRoads => [
    for (final area in widget.avoidAreas)
      if (area.blocks(_vehicle)) area,
  ];

  LatLng? get _destination => _type == RouteDestinationType.victim
      ? _victim?.position
      : widget.ppsDestination;

  String get _label => _type == RouteDestinationType.victim
      ? _victim?.label ?? 'No open case with GPS'
      : widget.ppsLabel;

  @override
  void initState() {
    super.initState();
    _service = widget.routeService ?? OsrmRouteService();
    _computeRoute();
  }

  bool _sameAvoidAreas(List<AvoidArea> a, List<AvoidArea> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!a[i].sameAs(b[i])) return false;
    }
    return true;
  }

  bool _movedFar(LatLng? from, LatLng? to) {
    if (from == null || to == null) return from != to;
    return const Distance().as(LengthUnit.Meter, from, to) > _rerouteMeters;
  }

  @override
  void didUpdateWidget(covariant SuggestedRoutePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the victim the responder is already routing to, even when a more
    // urgent case arrives and the list order changes.
    if (_chosenVictimId == null && oldWidget.victims.isNotEmpty) {
      _chosenVictimId = oldWidget.victims.first.id;
    }
    if (_destination != _routedDestination ||
        _movedFar(_routedOrigin, widget.origin) ||
        !_sameAvoidAreas(_routedAvoid, widget.avoidAreas)) {
      _computeRoute();
    }
  }

  /// Tells the map after this frame, because a route can be cleared while the
  /// screen is still building.
  void _report(RouteComparison? comparison, int requestId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Skip it when the new route has already arrived.
      if (mounted && requestId == _requestId && _comparison == comparison) {
        widget.onRouteChanged?.call(comparison);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _computeRoute() async {
    final requestId = ++_requestId;
    final origin = widget.origin;
    final destination = _destination;
    final avoid = widget.avoidAreas;
    final vehicle = _vehicle;
    // Another vehicle may not use the old route, so it is a new trip too.
    final newTrip =
        destination != _routedDestination || vehicle != _routedVehicle;

    _routedOrigin = origin;
    _routedDestination = destination;
    _routedAvoid = avoid;
    _routedVehicle = vehicle;

    if (origin == null || destination == null) {
      _comparison = null;
      _loading = false;
      _report(null, requestId);
      return;
    }

    // A new destination must not show the old route while loading.
    if (newTrip) {
      _comparison = null;
      _report(null, requestId);
    }
    _loading = true;

    final result = await _service.compareRoutes(
      origin,
      destination,
      avoid: avoid,
      vehicle: vehicle,
    );
    // An older answer that arrives late is ignored.
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _comparison = result;
      _loading = false;
    });
    widget.onRouteChanged?.call(result);
  }

  void _selectDestination(RouteDestinationType type) {
    if (_type == type) return;
    setState(() {
      _chosenType = type;
      _computeRoute();
    });
  }

  void _selectVictim(String? id) {
    if (id == null || id == _victim?.id) return;
    setState(() {
      _chosenVictimId = id;
      _computeRoute();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final closedRoads = _closedRoads;

    return Card(
      key: const Key('suggestedRoutePanel'),
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.all(12),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.alt_route, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Suggested Route',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Recalculate route',
                  icon: const Icon(Icons.refresh, size: 20),
                  visualDensity: VisualDensity.compact,
                  onPressed: _loading
                      ? null
                      : () => setState(() {
                          _computeRoute();
                        }),
                ),
                if (widget.onClose != null)
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onClose,
                  ),
              ],
            ),
            const SizedBox(height: 6),

            // Destination chooser: Victim or PPS
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<RouteDestinationType>(
                  key: const Key('routeDestinationSelector'),
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: [
                    ButtonSegment(
                      value: RouteDestinationType.victim,
                      label: const Text('Victim'),
                      icon: const Icon(Icons.person_pin_circle, size: 16),
                      enabled: widget.victims.isNotEmpty,
                    ),
                    ButtonSegment(
                      value: RouteDestinationType.pps,
                      label: const Text('PPS'),
                      icon: const Icon(Icons.house, size: 16),
                      enabled: widget.ppsDestination != null,
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      _selectDestination(selection.first);
                    }
                  },
                ),
                if (closedRoads.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(
                      Icons.block,
                      size: 14,
                      color: Colors.red,
                    ),
                    label: Text(
                      '${closedRoads.length} impassable',
                      style: theme.textTheme.labelSmall,
                    ),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: Colors.red.shade50,
                    side: BorderSide(color: Colors.red.shade200),
                    onPressed: () =>
                        setState(() => _showAvoidList = !_showAvoidList),
                  ),
              ],
            ),
            const SizedBox(height: 6),

            VehicleSelector(
              value: _vehicle,
              onChanged: (vehicle) => setState(() {
                _vehicle = vehicle;
                _computeRoute();
              }),
            ),
            const SizedBox(height: 6),

            if (_type == RouteDestinationType.victim && _victim != null)
              DropdownButton<String>(
                key: const Key('routeVictimPicker'),
                isExpanded: true,
                isDense: true,
                value: _victim!.id,
                items: [
                  for (final v in widget.victims)
                    DropdownMenuItem(
                      value: v.id,
                      child: Text(
                        v.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _selectVictim,
              )
            else
              Text(
                'To: $_label',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),

            if (_showAvoidList && closedRoads.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: closedRoads.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final area = closedRoads[index];
                    return Chip(
                      avatar: const Icon(
                        Icons.block,
                        size: 14,
                        color: Colors.red,
                      ),
                      label: Text(
                        area.label.isEmpty ? 'Blocked road' : area.label,
                        style: theme.textTheme.labelSmall,
                      ),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: Colors.red.shade50,
                      side: BorderSide(color: Colors.red.shade200),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 10),

            if (widget.origin == null)
              Text(
                'Waiting for your GPS position. Turn on location to get a route.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else if (_loading && _comparison == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_destination == null)
              Text(
                'No destination coordinates available.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else if (_comparison != null)
              _buildComparisonSummary(theme, _comparison!),

            if (_service.isDemoServer) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: Colors.orange.shade800,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Using public OSRM demo server (not for production).',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.orange.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildComparisonSummary(ThemeData theme, RouteComparison comparison) {
    final safe = comparison.safe;
    final original = comparison.original;

    final Color badgeColor;
    final IconData badgeIcon;
    final String statusText;

    // Without a road route, blocked roads cannot be checked, so never say
    // the way is clear.
    var title = comparison.safeLabel;
    switch (comparison.status) {
      case _ when safe.isEstimate:
        title = 'Straight-line estimate';
        badgeColor = Colors.orange.shade800;
        badgeIcon = Icons.warning_amber_rounded;
        statusText =
            'No road route (offline or server error). Impassable roads are '
            'NOT checked. Proceed with caution.';
      case SafeRouteStatus.originalIsSafe:
        badgeColor = Colors.green.shade700;
        badgeIcon = Icons.check_circle;
        statusText = comparison.cautions.isEmpty
            ? 'Original route is clear of marked impassable roads.'
            : 'Open for ${_vehicle.label}, but part of this route is flooded. '
                  'Drive with care.';
      case SafeRouteStatus.alternativeFound:
        badgeColor = Colors.blue.shade700;
        badgeIcon = Icons.alt_route;
        statusText =
        '${comparison.safeLabel} avoids ${comparison.blockedOnOriginal.length} blocked road(s).';
      case SafeRouteStatus.fallback:
        badgeColor = Colors.orange.shade800;
        badgeIcon = Icons.warning_amber_rounded;
        statusText =
        'Avoidance failed — showing normal route as fallback. Proceed with caution.';
    }

    return Container(
      key: const Key('routeComparisonSummary'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(badgeIcon, size: 18, color: badgeColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(statusText, style: theme.textTheme.bodySmall),
          FloodRouteNotes(comparison: comparison),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _metricTile(theme, 'Distance', safe.distanceLabel),
              _metricTile(theme, 'ETA', safe.etaLabel),
              if (comparison.status == SafeRouteStatus.alternativeFound)
                _metricTile(
                  theme,
                  'Normal',
                  '${original.distanceLabel} · ${original.etaLabel}',
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricTile(ThemeData theme, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: Colors.grey.shade600,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
