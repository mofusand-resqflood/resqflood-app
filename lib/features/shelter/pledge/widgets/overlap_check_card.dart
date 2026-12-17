// ResQFlood | Shelter Manager | Pledge: overlap check (RQF-428)
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../services/pledge_overlap_service.dart';

/// Card shown inside the New Aid Pledge form. It checks whether other teams
/// or agencies already pledged the same category for the same sector and
/// recommends how to redistribute. It is only advice: it never blocks the
/// manager from submitting.
class OverlapCheckCard extends StatefulWidget {
  const OverlapCheckCard({
    super.key,
    required this.sector,
    required this.category,
    required this.service,
    this.itemName,
    this.quantity,
    this.unit,
    this.debounce = const Duration(milliseconds: 700),
  });

  final String sector;
  final String category;
  final String? itemName;
  final double? quantity;
  final String? unit;
  final PledgeOverlapService service;

  /// How long to wait after the last change before asking the server.
  final Duration debounce;

  @override
  State<OverlapCheckCard> createState() => _OverlapCheckCardState();
}

enum _CheckState { idle, loading, done, unavailable }

class _OverlapCheckCardState extends State<OverlapCheckCard> {
  _CheckState _state = _CheckState.idle;
  OverlapCheckResult? _result;
  Timer? _timer;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant OverlapCheckCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only the sector and category decide the overlap, so quantity or item
    // name edits do not ask the server again.
    if (oldWidget.sector.trim() != widget.sector.trim() ||
        oldWidget.category != widget.category) {
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    _requestId++;

    if (widget.sector.trim().isEmpty) {
      _state = _CheckState.idle;
      _result = null;
      return;
    }
    if (!widget.service.isAvailable) {
      _state = _CheckState.unavailable;
      _result = null;
      return;
    }

    _state = _CheckState.loading;
    final id = _requestId;
    _timer = Timer(widget.debounce, () => _run(id));
  }

  Future<void> _run(int id) async {
    final result = await widget.service.check(
      sector: widget.sector,
      category: widget.category,
      itemName: widget.itemName,
      quantity: widget.quantity,
      unit: widget.unit,
    );
    // A newer check started while this one was running.
    if (!mounted || id != _requestId) return;
    setState(() {
      _result = result;
      _state = result == null ? _CheckState.unavailable : _CheckState.done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final result = _state == _CheckState.done ? _result : null;
    final hasOverlap = result != null && result.hasOverlap;

    final borderColor = hasOverlap ? colors.error : colors.outlineVariant;
    final bgColor = hasOverlap
        ? colors.errorContainer.withValues(alpha: 0.35)
        : colors.surfaceContainerLow;

    final String title;
    final IconData icon;
    final String message;
    switch (_state) {
      case _CheckState.idle:
        title = 'Pledge Overlap Check';
        icon = Icons.travel_explore;
        message =
            'Enter the target area to check whether other teams already '
            'pledged the same category there.';
      case _CheckState.loading:
        title = 'Checking for overlap...';
        icon = Icons.travel_explore;
        message = 'Looking at open pledges for this area and category.';
      case _CheckState.unavailable:
        title = 'Overlap check unavailable';
        icon = Icons.cloud_off_outlined;
        message =
            'The overlap check could not run right now. You can still '
            'submit this pledge.';
      case _CheckState.done:
        title = hasOverlap
            ? 'Potential Overlap (${result.overlapCount})'
            : 'No Pledge Overlap Detected';
        icon = hasOverlap
            ? Icons.warning_amber_rounded
            : Icons.check_circle_outline_rounded;
        message = result?.recommendation ?? '';
    }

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
                  icon,
                  color: hasOverlap ? colors.error : colors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: hasOverlap ? colors.onErrorContainer : null,
                    ),
                  ),
                ),
                if (hasOverlap)
                  Chip(
                    key: const Key('overlap_source_badge'),
                    label: Text(
                      result.usedFallback ? 'Rule Check' : 'AI Check',
                      style: theme.textTheme.labelSmall,
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              message,
              key: const Key('overlap_recommendation_text'),
              style: theme.textTheme.bodySmall,
            ),
            if (hasOverlap) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in result.overlaps)
                    Chip(
                      key: Key('overlap_item_${p.id}'),
                      label: Text(
                        '${p.isMine ? 'Your shelter' : p.agencyName} · '
                        '${p.quantityText} ${p.unit}',
                        style: theme.textTheme.labelSmall,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'You can still submit this pledge if the extra supply is '
                'needed.',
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
 