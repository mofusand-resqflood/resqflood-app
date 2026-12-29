// ResQFlood | First Responder / Shelter Manager | Route widgets (RQF-341)
//
// The vehicle selector and the flood cautions, shared by the responder route
// panel and the shelter route comparison card.
import 'package:flutter/material.dart';

import '../models/road_status.dart';
import '../services/osrm_route_service.dart';
import 'road_trust_badge.dart';

class VehicleSelector extends StatelessWidget {
  const VehicleSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final VehicleProfile value;
  final ValueChanged<VehicleProfile> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      children: [
        for (final vehicle in VehicleProfile.values)
          ChoiceChip(
            key: Key('vehicle_${vehicle.name}'),
            avatar: Icon(vehicle.icon, size: 16),
            label: Text(vehicle.label),
            selected: vehicle == value,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) {
              if (vehicle != value) onChanged(vehicle);
            },
          ),
      ],
    );
  }
}

/// Amber badges for flooded roads on the route, and detours for the roads on
/// the route or avoided by it.
class FloodRouteNotes extends StatelessWidget {
  const FloodRouteNotes({super.key, required this.comparison});

  final RouteComparison comparison;

  @override
  Widget build(BuildContext context) {
    final cautions = comparison.cautions;
    final detours = {
      for (final area in [...comparison.blockedOnOriginal, ...cautions])
        if (area.detourLabel != null) '${area.label}. ${area.detourLabel}',
    };
    if (cautions.isEmpty && detours.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final area in cautions)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: RoadChip.caution('${area.label}: ${area.cautionLabel}'),
            ),
          for (final detour in detours)
            Text(detour, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
