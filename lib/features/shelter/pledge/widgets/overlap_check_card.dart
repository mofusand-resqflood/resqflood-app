// ResQFlood | Shelter Manager | Pledge: AI overlap check (RQF-428)
import 'package:flutter/material.dart';

/// Lightweight record representing an existing pledge compared for overlap.
class OverlapPledgeEntry {
  const OverlapPledgeEntry({
    required this.id,
    required this.agencyName,
    required this.sector,
    required this.category,
    required this.quantity,
    required this.unit,
    required this.status,
  });

  final String id;
  final String agencyName;
  final String sector;
  final String category;
  final int quantity;
  final String unit;
  final String status;

  bool get isOpen => const {
    'open',
    'pending',
    'pledged',
    'en_route',
    'in_transit',
  }.contains(status.trim().toLowerCase());
}

/// Result of checking a draft pledge against existing open pledges.
class OverlapCheckResult {
  const OverlapCheckResult({
    required this.overlaps,
    required this.recommendation,
    this.usedFallback = true,
  });

  final List<OverlapPledgeEntry> overlaps;
  final String recommendation;
  final bool usedFallback;

  bool get hasOverlap => overlaps.isNotEmpty;
  int get overlapCount => overlaps.length;

  /// SQL/rule-based fallback: same sector, same category, open pledges.
  factory OverlapCheckResult.evaluateRule({
    required String sector,
    required String category,
    required List<OverlapPledgeEntry> existingPledges,
    String unit = 'units',
  }) {
    final normSector = sector.trim().toLowerCase();
    final normCategory = category.trim().toLowerCase();

    final matches = existingPledges.where((p) {
      return p.isOpen &&
          p.sector.trim().toLowerCase() == normSector &&
          p.category.trim().toLowerCase() == normCategory;
    }).toList();

    if (matches.isEmpty) {
      return const OverlapCheckResult(
        overlaps: [],
        recommendation:
        'No overlapping open pledges found for this sector and category.',
        usedFallback: true,
      );
    }

    final totalUnits = matches.fold<int>(0, (sum, p) => sum + p.quantity);
    final agencies = matches.map((p) => p.agencyName).join(', ');

    return OverlapCheckResult(
      overlaps: matches,
      recommendation:
      '${matches.length} open pledge(s) already cover $category in $sector '
          '($totalUnits $unit from $agencies). Consider redistributing part of '
          'this pledge to an adjacent underserved sector.',
      usedFallback: true,
    );
  }
}

/// Card displayed inside the New Aid Pledge form before submission.
/// Always informational — it never blocks the shelter manager from submitting.
class OverlapCheckCard extends StatelessWidget {
  const OverlapCheckCard({
    super.key,
    required this.result,
  });

  final OverlapCheckResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasOverlap = result.hasOverlap;

    final borderColor = hasOverlap ? colors.error : colors.outlineVariant;
    final bgColor = hasOverlap
        ? colors.errorContainer.withValues(alpha: 0.35)
        : colors.surfaceContainerLow;
    final iconColor = hasOverlap ? colors.error : colors.primary;

    return Card(
      key: const Key('overlap_check_card'),
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  hasOverlap
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_outline_rounded,
                  color: iconColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasOverlap
                        ? 'Potential Overlap (${result.overlapCount})'
                        : 'No Pledge Overlap Detected',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: hasOverlap ? colors.onErrorContainer : null,
                    ),
                  ),
                ),
                Chip(
                  key: const Key('overlap_source_badge'),
                  label: Text(
                    result.usedFallback ? 'Fallback Rule' : 'AI Check',
                    style: theme.textTheme.labelSmall,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              result.recommendation,
              key: const Key('overlap_recommendation_text'),
              style: theme.textTheme.bodySmall,
            ),
            if (hasOverlap) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: result.overlaps
                    .map(
                      (p) => Chip(
                    key: Key('overlap_item_${p.id}'),
                    label: Text(
                      '${p.agencyName} · ${p.quantity} ${p.unit}',
                      style: theme.textTheme.labelSmall,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                )
                    .toList(),
              ),
              const SizedBox(height: 6),
              Text(
                'You can still submit this pledge if the additional supply is needed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}