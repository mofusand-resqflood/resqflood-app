// ResQFlood | Shelter Manager | Home: AI top need now (RQF-411)
import 'package:flutter/material.dart';

import '../../../../services/dispatch_match_service.dart';
import '../../../../services/pledge_service.dart';
import '../../pledge/new_aid_pledge_sheet.dart';
import '../../../../models/area_need.dart';
import '../../../../services/needs_service.dart';

/// Callback fired when the manager taps "Pledge This Aid Now" with the
/// pre-filled area and items.
typedef OnPledgeTopNeed = void Function(TopNeedRecommendation recommendation);

/// RQF-411: Displays the highest-priority field need with depot stock match
/// percentage and a one-tap "Pledge This Aid Now" button.
class TopNeedCard extends StatefulWidget {
  const TopNeedCard({
    super.key,
    this.recommendation,
    this.service,
    this.sectors,
    this.needsService = const NeedsService(),
    this.onPledge,
    this.pledgeService,
  });

  /// Optional pre-loaded recommendation (skips async fetch).
  final TopNeedRecommendation? recommendation;

  /// Optional service override (used in tests).
  final DispatchMatchService? service;

  /// Candidate sectors to rank. When null, the real shelter needs are read.
  final List<SectorNeed>? sectors;

  final NeedsService needsService;

  /// Called when "Pledge This Aid Now" is tapped. When null (the normal case)
  /// the pledge form opens with the area and items pre-filled.
  final OnPledgeTopNeed? onPledge;

  /// Pledge service used by the form (tests pass their own).
  final PledgeService? pledgeService;

  @override
  State<TopNeedCard> createState() => _TopNeedCardState();
}

class _TopNeedCardState extends State<TopNeedCard> {
  Future<TopNeedRecommendation?>? _future;

  @override
  void initState() {
    super.initState();
    if (widget.recommendation == null) {
      _future = _load();
    }
  }

  /// Null when no shelter has an unmet need, or the needs cannot be read.
  Future<TopNeedRecommendation?> _load() async {
    var sectors = widget.sectors;
    if (sectors == null) {
      try {
        sectors = sectorsFromNeeds(await widget.needsService.getAreaNeeds());
      } catch (_) {
        return null;
      }
    }
    if (sectors.isEmpty) return null;
    final service = widget.service ?? const DispatchMatchService();
    return service.getTopNeed(sectors: sectors);
  }

  Future<void> _handlePledge(
    BuildContext context,
    TopNeedRecommendation rec,
  ) async {
    if (widget.onPledge != null) {
      widget.onPledge!(rec);
      return;
    }
    await NewAidPledgeSheet.show(
      context,
      prefill: rec.toPledgePrefill(),
      pledgeService: widget.pledgeService,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.recommendation != null) {
      return _TopNeedCardContent(
        recommendation: widget.recommendation!,
        onPledge: () => _handlePledge(context, widget.recommendation!),
      );
    }

    return FutureBuilder<TopNeedRecommendation?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.data == null) {
          return const Card(
            key: Key('top_need_card_empty'),
            margin: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('No unmet shelter needs to show.'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Card(
            key: Key('top_need_card_loading'),
            margin: EdgeInsets.all(16),
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        final rec = snapshot.data!;
        return _TopNeedCardContent(
          recommendation: rec,
          onPledge: () => _handlePledge(context, rec),
        );
      },
    );
  }
}

/// One ranking entry per area that still has an unmet need.
List<SectorNeed> sectorsFromNeeds(List<AreaNeed> needs) {
  final sectors = <SectorNeed>[];
  for (final need in needs) {
    final items = [
      for (final supply in need.supply)
        if (supply.needed > supply.supplied)
          SectorNeedItem(
            name: supply.category,
            unmetQuantity: (supply.needed - supply.supplied).ceil(),
            unit: 'units',
            availableStock: supply.supplied.floor(),
          ),
    ];
    if (items.isEmpty) continue;
    sectors.add(
      SectorNeed(
        area: need.targetArea,
        severity: need.severityRank + 1,
        items: items,
      ),
    );
  }
  return sectors;
}

class _TopNeedCardContent extends StatelessWidget {
  const _TopNeedCardContent({
    required this.recommendation,
    required this.onPledge,
  });

  final TopNeedRecommendation recommendation;
  final VoidCallback onPledge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rec = recommendation;

    return Card(
      key: const Key('top_need_card'),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  rec.usedFallback ? Icons.rule : Icons.auto_awesome,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI Top Need Now',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  key: const Key('top_need_source_badge'),
                  label: Text(rec.usedFallback ? 'Rule-based' : 'AI Match'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: rec.usedFallback
                      ? colors.secondaryContainer
                      : colors.primaryContainer,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              rec.area,
              key: const Key('top_need_area'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              rec.reason,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: rec.items
                  .map(
                    (item) => Chip(
                      label: Text(
                        '${item.name} · ${item.unmetQuantity} ${item.unit}',
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Depot Stock Match',
                  style: theme.textTheme.labelMedium,
                ),
                Text(
                  '${rec.stockMatchPercent}%',
                  key: const Key('top_need_stock_match'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: rec.stockMatchPercent / 100.0,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('home_top_need_pledge_button'),
                onPressed: onPledge,
                icon: const Icon(Icons.volunteer_activism_outlined),
                label: const Text('Pledge This Aid Now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}