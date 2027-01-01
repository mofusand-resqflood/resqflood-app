// ResQFlood | First Responder | Maps: Hotspots layer
//
// RQF-375: the "Hotspots Detected" layer on the tactical map. Each hotspot
// (3 or more open cases within 300 m, from HotspotService) is drawn as a
// 300 m circle with a badge that shows how many cases are inside.
// The colour follows the highest priority case in the hotspot.
//
// Put this widget inside FlutterMap(children: [...]).
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../../services/hotspot_service.dart';
import '../../home/widgets/mini_operational_map.dart';

class HotspotLayer extends StatelessWidget {
  const HotspotLayer({super.key, required this.hotspots, this.onHotspotTap});

  final List<Hotspot> hotspots;

  /// Called when a hotspot count badge is tapped.
  final ValueChanged<Hotspot>? onHotspotTap;

  @override
  Widget build(BuildContext context) {
    if (hotspots.isEmpty) return const SizedBox.shrink();

    return Stack(
      key: const Key('hotspot_layer'),
      fit: StackFit.expand,
      children: [
        CircleLayer(
          circles: [
            for (final hotspot in hotspots)
              CircleMarker(
                key: ValueKey('hotspot-circle-${hotspot.id}'),
                point: hotspot.center,
                radius: hotspot.radiusMeters,
                useRadiusInMeter: true,
                color: _color(hotspot).withValues(alpha: 0.18),
                borderColor: _color(hotspot),
                borderStrokeWidth: 2,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            for (final hotspot in hotspots)
              Marker(
                key: ValueKey('hotspot-badge-${hotspot.id}'),
                point: hotspot.center,
                width: 48,
                height: 48,
                child: _HotspotBadge(
                  hotspot: hotspot,
                  color: _color(hotspot),
                  onTap: onHotspotTap == null
                      ? null
                      : () => onHotspotTap!(hotspot),
                ),
              ),
          ],
        ),
      ],
    );
  }

  static Color _color(Hotspot hotspot) =>
      OperationalMapColors.forPriority(hotspot.topPriority);
}

class _HotspotBadge extends StatelessWidget {
  const _HotspotBadge({required this.hotspot, required this.color, this.onTap});

  final Hotspot hotspot;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label =
        'Hotspot: ${hotspot.count} cases within '
        '${hotspot.radiusMeters.round()} m, top priority ${hotspot.topPriority}';

    return Tooltip(
      message: label,
      child: Semantics(
        button: onTap != null,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.9),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(blurRadius: 4, color: Colors.black38),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${hotspot.count}',
                  key: ValueKey('hotspot-count-${hotspot.id}'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    height: 1,
                  ),
                ),
                const Text(
                  'cases',
                  style: TextStyle(color: Colors.white, fontSize: 9, height: 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
