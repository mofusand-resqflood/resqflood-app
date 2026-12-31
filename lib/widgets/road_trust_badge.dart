// ResQFlood | All roles | Flooded road badge, chip and map pin (RQF-341)
//
// Shared by residents, first responders and shelter managers, so a road looks
// the same everywhere.
import 'package:flutter/material.dart';

import '../models/road_status.dart';

/// "Official JKR", "Responder Verified" or "Resident Pending".
class RoadTrustBadge extends StatelessWidget {
  const RoadTrustBadge({super.key, required this.source, this.label});

  final RoadSourceType source;

  /// Translated text. English when null.
  final String? label;

  @override
  Widget build(BuildContext context) => RoadChip(
    label: label ?? source.label,
    icon: source.icon,
    color: source.color,
  );
}

/// Small coloured label with an icon.
class RoadChip extends StatelessWidget {
  const RoadChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.onColor = Colors.white,
  });

  RoadChip.tier(PassabilityTier tier, {super.key, String? label})
    : label = label ?? tier.label,
      icon = tier.icon,
      color = tier.color,
      onColor = tier.onColor;

  /// Amber caution with black text.
  RoadChip.caution(this.label, {super.key})
    : icon = PassabilityTier.oneLane.icon,
      color = PassabilityTier.oneLane.color,
      onColor = PassabilityTier.oneLane.onColor;

  final String label;
  final IconData? icon;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: onColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: onColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Map pin: the colour is the passability, the corner icon is the trust.
class FloodRoadPin extends StatelessWidget {
  const FloodRoadPin({super.key, required this.tier, required this.source});

  static const double size = 38;

  final PassabilityTier tier;
  final RoadSourceType source;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Align(
          alignment: Alignment.bottomLeft,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: tier.color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Icon(tier.icon, size: 16, color: tier.onColor),
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: source.color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Icon(source.icon, size: 11, color: Colors.white),
          ),
        ),
      ],
    );
  }
}
