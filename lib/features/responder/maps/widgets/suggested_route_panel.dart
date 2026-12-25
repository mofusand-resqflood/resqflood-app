// ResQFlood | First Responder | Maps: Route avoiding impassable roads (RQF-376)
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../services/osrm_route_service.dart';

/// Destination type for responder routing.
enum RouteDestinationType { victim, pps }

/// Panel that compares the normal fastest route with a safe route that
/// avoids impassable roads, displays distance and ETA, and falls back to
/// the normal route when avoidance fails.
class SuggestedRoutePanel extends StatefulWidget {
  const SuggestedRoutePanel({
    super.key,
    required this.origin,
    this.victimDestination,
    this.victimLabel = 'Victim Location',
    this.ppsDestination,
    this.ppsLabel = 'Nearest PPS',
    this.avoidAreas = const [],
    this.routeService,
    this.onRouteChanged,
    this.onClose,
  });

  final LatLng origin;
  final LatLng? victimDestination;
  final String victimLabel;
  final LatLng? ppsDestination;
  final String ppsLabel;
  final List<AvoidArea> avoidAreas;
  final OsrmRouteService? routeService;
  final ValueChanged<RouteComparison?>? onRouteChanged;
  final VoidCallback? onClose;

  @override
  State<SuggestedRoutePanel> createState() => _SuggestedRoutePanelState();
}

class _SuggestedRoutePanelState extends State<SuggestedRoutePanel> {
  late final OsrmRouteService _service;
  late RouteDestinationType _selectedType;
  RouteComparison? _comparison;
  bool _loading = false;
  bool _showAvoidList = false;

  LatLng? get _activeDestination => _selectedType == RouteDestinationType.victim
      ? widget.victimDestination
      : widget.ppsDestination;

  String get _activeLabel => _selectedType == RouteDestinationType.victim
      ? widget.victimLabel
      : widget.ppsLabel;

  @override
  void initState() {
    super.initState();
    _service = widget.routeService ?? OsrmRouteService();
    _selectedType = widget.victimDestination != null
        ? RouteDestinationType.victim
        : RouteDestinationType.pps;
    _computeRoute();
  }

  bool _sameAvoidAreas(List<AvoidArea> a, List<AvoidArea> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].center != b[i].center ||
          a[i].radiusMeters != b[i].radiusMeters) {
        return false;
      }
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant SuggestedRoutePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.origin != widget.origin ||
        oldWidget.victimDestination != widget.victimDestination ||
        oldWidget.ppsDestination != widget.ppsDestination ||
        !_sameAvoidAreas(oldWidget.avoidAreas, widget.avoidAreas)) {
      _computeRoute();
    }
  }

  Future<void> _computeRoute() async {
    final dest = _activeDestination;
    if (dest == null) {
      setState(() {
        _comparison = null;
        _loading = false;
      });
      widget.onRouteChanged?.call(null);
      return;
    }

    setState(() => _loading = true);
    final result = await _service.compareRoutes(
      widget.origin,
      dest,
      avoid: widget.avoidAreas,
    );
    if (!mounted) return;
    setState(() {
      _comparison = result;
      _loading = false;
    });
    widget.onRouteChanged?.call(result);
  }

  void _selectDestination(RouteDestinationType type) {
    if (_selectedType == type) return;
    setState(() => _selectedType = type);
    _computeRoute();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: const Key('suggestedRoutePanel'),
      margin: const EdgeInsets.all(12),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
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
                  onPressed: _loading ? null : _computeRoute,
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
            Row(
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
                      enabled: widget.victimDestination != null,
                    ),
                    ButtonSegment(
                      value: RouteDestinationType.pps,
                      label: const Text('PPS'),
                      icon: const Icon(Icons.house, size: 16),
                      enabled: widget.ppsDestination != null,
                    ),
                  ],
                  selected: {_selectedType},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      _selectDestination(selection.first);
                    }
                  },
                ),
                if (widget.avoidAreas.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(
                      Icons.block,
                      size: 14,
                      color: Colors.red,
                    ),
                    label: Text(
                      '${widget.avoidAreas.length} avoided',
                      style: theme.textTheme.labelSmall,
                    ),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: Colors.red.shade50,
                    side: BorderSide(color: Colors.red.shade200),
                    onPressed: () =>
                        setState(() => _showAvoidList = !_showAvoidList),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),

            Text(
              'To: $_activeLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),

            if (_showAvoidList && widget.avoidAreas.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.avoidAreas.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final area = widget.avoidAreas[index];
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

            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_activeDestination == null)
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

    switch (comparison.status) {
      case SafeRouteStatus.originalIsSafe:
        badgeColor = Colors.green.shade700;
        badgeIcon = Icons.check_circle;
        statusText = 'Original route is clear of marked impassable roads.';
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
                  comparison.safeLabel,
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
          const SizedBox(height: 8),
          Row(
            children: [
              _metricTile(theme, 'Distance', safe.distanceLabel),
              const SizedBox(width: 16),
              _metricTile(theme, 'ETA', safe.etaLabel),
              if (comparison.status == SafeRouteStatus.alternativeFound) ...[
                const SizedBox(width: 16),
                _metricTile(
                  theme,
                  'Normal',
                  '${original.distanceLabel} · ${original.etaLabel}',
                ),
              ],
            ],
          ),
          if (safe.isEstimate) ...[
            const SizedBox(height: 4),
            Text(
              'Straight-line estimate (${safe.fallbackReason?.name ?? 'offline'}).',
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.grey.shade700,
              ),
            ),
          ],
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