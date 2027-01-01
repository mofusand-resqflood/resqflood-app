// ResQFlood | First Responder | Requests: Headcount, tags, depth, description (RQF-371)
import 'package:flutter/material.dart';

class IncidentInfoSection extends StatelessWidget {
  const IncidentInfoSection({
    super.key,
    required this.headcount,
    this.vulnerableTags = const [],
    this.aiDepthMinMeters,
    this.aiDepthMaxMeters,
    this.waterDepthCategory,
    this.description = '',
  });

  final int headcount;
  final List<String> vulnerableTags;
  final double? aiDepthMinMeters;
  final double? aiDepthMaxMeters;
  final String? waterDepthCategory;
  final String description;

  static const List<String> knownVulnerableCategories = [
    'Elderly',
    'Child',
    'Disabled',
    'Pregnant',
    'Pets',
  ];

  String get formattedDepthRange {
    final min = aiDepthMinMeters;
    final max = aiDepthMaxMeters;
    if (min != null && max != null) {
      return '${_formatMeters(min)} to ${_formatMeters(max)} m';
    }
    if (min != null) {
      return '>= ${_formatMeters(min)} m';
    }
    if (max != null) {
      return '<= ${_formatMeters(max)} m';
    }
    final category = waterDepthCategory?.trim() ?? '';
    if (category.isNotEmpty) {
      return category;
    }
    return 'Not estimated';
  }

  static String _formatMeters(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(1);
    }
    final fixed = value.toStringAsFixed(2);
    return fixed.endsWith('0') ? value.toStringAsFixed(1) : fixed;
  }

  List<String> get normalizedTags {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in vulnerableTags) {
      final formatted = _normalizeTag(raw);
      if (formatted.isNotEmpty && seen.add(formatted)) {
        result.add(formatted);
      }
    }
    return result;
  }

  static String _normalizeTag(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    switch (trimmed.toLowerCase()) {
      case 'elderly':
        return 'Elderly';
      case 'child':
      case 'children':
        return 'Child';
      case 'disabled':
      case 'disability':
        return 'Disabled';
      case 'pregnant':
        return 'Pregnant';
      case 'pet':
      case 'pets':
        return 'Pets';
      default:
        return trimmed[0].toUpperCase() + trimmed.substring(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tags = normalizedTags;
    final cleanDescription = description.trim();

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Incident Information',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    icon: Icons.groups_rounded,
                    label: 'Headcount',
                    value: '$headcount ${headcount == 1 ? 'person' : 'people'}',
                    accentColor: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.water_rounded,
                    label: 'AI Water Depth',
                    value: formattedDepthRange,
                    accentColor: Colors.blue.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Vulnerable Groups',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (tags.isEmpty)
              Text(
                'None reported',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tags
                    .map((tag) => _VulnerableTagChip(tag: tag))
                    .toList(),
              ),
            const SizedBox(height: 14),
            Text(
              'Situation Description',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.6,
                  ),
                ),
              ),
              child: Text(
                cleanDescription.isEmpty
                    ? 'No additional incident description provided.'
                    : cleanDescription,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.4,
                  color: cleanDescription.isEmpty
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _VulnerableTagChip extends StatelessWidget {
  const _VulnerableTagChip({required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context) {
    final config = _styleForTag(tag);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: config.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: config.color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.icon, size: 15, color: config.color),
          const SizedBox(width: 6),
          Text(
            tag,
            style: TextStyle(
              color: config.color,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }

  static ({IconData icon, Color color}) _styleForTag(String tag) {
    switch (tag.toLowerCase()) {
      case 'elderly':
        return (icon: Icons.elderly_rounded, color: Colors.deepOrange.shade700);
      case 'child':
        return (icon: Icons.child_care_rounded, color: Colors.amber.shade900);
      case 'disabled':
        return (icon: Icons.accessible_rounded, color: Colors.purple.shade700);
      case 'pregnant':
        return (
          icon: Icons.pregnant_woman_rounded,
          color: Colors.pink.shade700,
        );
      case 'pets':
        return (icon: Icons.pets_rounded, color: Colors.teal.shade700);
      default:
        return (
          icon: Icons.health_and_safety_rounded,
          color: Colors.indigo.shade700,
        );
    }
  }
}
