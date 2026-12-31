// ResQFlood | Resident | Nearby: flooded road status board
//
// RQF-323: verified blocked roads.
// RQF-341: counters, filters, trust badges, detours and one-tap answers
// ("Still Flooded" / "Water Receded"), also from the list saved offline.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../models/blocked_road.dart';
import '../../../../models/road_status.dart';
import '../../../../services/blocked_road_service.dart';
import '../../../../widgets/road_trust_badge.dart';
import 'flood_labels.dart';

class BlockedRoadsList extends StatefulWidget {
  const BlockedRoadsList({
    super.key,
    this.blockedRoadService,
    this.feedbackService,
  });

  /// Tests pass a fake service. The app uses the real one.
  final BlockedRoadService? blockedRoadService;
  final RoadFeedbackService? feedbackService;

  @override
  State<BlockedRoadsList> createState() => _BlockedRoadsListState();
}

class _BlockedRoadsListState extends State<BlockedRoadsList> {
  late final BlockedRoadService _service =
      widget.blockedRoadService ?? BlockedRoadService();
  late final RoadFeedbackService _feedback =
      widget.feedbackService ?? RoadFeedbackService();
  late final Stream<List<BlockedRoad>> _roads = _service.getVerifiedRoads();

  FloodType? _type;
  String? _district;
  WaterTrend? _trend;
  RoadCategory? _category;

  bool get _hasFilter =>
      _type != null || _district != null || _trend != null || _category != null;

  static String _time(DateTime time) =>
      DateFormat('dd/MM/yyyy HH:mm', 'en_US').format(time.toLocal());

  bool _matches(BlockedRoad road) {
    if (!_hasFilter) return true;
    final flood = road.flood;
    return !road.isHazard &&
        (_type == null || flood.floodType == _type) &&
        (_district == null || flood.district == _district) &&
        (_trend == null || flood.trend == _trend) &&
        (_category == null || flood.category == _category);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BlockedRoad>>(
      stream: _roads,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return FutureBuilder<CachedRoads?>(
            future: BlockedRoadCache.read(),
            builder: (context, cacheSnapshot) {
              final saved = cacheSnapshot.data;
              if (saved != null) {
                return _buildList(saved.roads, savedAt: saved.updatedAt);
              }
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 16.0),
                child: Text(
                  floodTexts(context).nearbyBlockedRoadsLoadFailed,
                  style: const TextStyle(color: Colors.grey),
                ),
              );
            },
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        return _buildList(snapshot.data ?? []);
      },
    );
  }

  Widget _buildList(List<BlockedRoad> roads, {DateTime? savedAt}) {
    final t = floodTexts(context);
    final shown = roads.where(_matches).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (roads.isNotEmpty)
          Text(
            t.blockedRoads,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        if (savedAt != null)
          Padding(
            key: const Key('flood_offline_note'),
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              t.floodOfflineSaved(_time(savedAt)),
              style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
            ),
          ),
        if (roads.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0),
            child: Text(
              t.nearbyNoVerifiedBlockedRoads,
              style: const TextStyle(color: Colors.grey),
            ),
          )
        else ...[
          const SizedBox(height: 8),
          _counters(roads),
          const SizedBox(height: 8),
          _filters(roads),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                t.floodFilterNoMatch,
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          for (final road in shown) _card(road),
        ],
      ],
    );
  }

  /// Hazard pins are not flooded roads, so they are not counted.
  Widget _counters(List<BlockedRoad> roads) {
    final t = floodTexts(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final tier in PassabilityTier.values)
            Expanded(
              child: Container(
                key: Key('flood_count_${tier.code}'),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: tier.color,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Text(
                      '${roads.where((r) => !r.isHazard && r.displayTier == tier).length}',
                      style: TextStyle(
                        color: tier.onColor,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      t.tierCount(tier),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: tier.onColor, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filters(List<BlockedRoad> roads) {
    final t = floodTexts(context);
    final districts = {
      for (final road in roads) ?road.flood.district,
      // Keep the chosen district when its last road leaves the list.
      ?_district,
    }.toList()..sort();

    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _FilterMenu<FloodType>(
          key: const Key('flood_filter_type'),
          title: t.floodFilterType,
          allLabel: t.floodFilterAll,
          value: _type,
          options: FloodType.values,
          labelOf: t.type,
          onChanged: (value) => setState(() => _type = value),
        ),
        _FilterMenu<String>(
          key: const Key('flood_filter_district'),
          title: t.floodFilterDistrict,
          allLabel: t.floodFilterAll,
          value: _district,
          options: districts,
          labelOf: (district) => district,
          onChanged: (value) => setState(() => _district = value),
        ),
        _FilterMenu<WaterTrend>(
          key: const Key('flood_filter_trend'),
          title: t.floodFilterTrend,
          allLabel: t.floodFilterAll,
          value: _trend,
          options: WaterTrend.values,
          labelOf: t.trend,
          onChanged: (value) => setState(() => _trend = value),
        ),
        _FilterMenu<RoadCategory>(
          key: const Key('flood_filter_category'),
          title: t.floodFilterCategory,
          allLabel: t.floodFilterAll,
          value: _category,
          options: RoadCategory.values,
          labelOf: t.category,
          onChanged: (value) => setState(() => _category = value),
        ),
        if (_hasFilter)
          TextButton(
            key: const Key('flood_filter_clear'),
            onPressed: () => setState(() {
              _type = null;
              _district = null;
              _trend = null;
              _category = null;
            }),
            child: Text(t.floodFilterClear),
          ),
      ],
    );
  }

  Widget _card(BlockedRoad road) {
    final t = floodTexts(context);
    final flood = road.flood;
    final color = road.isHazard
        ? PassabilityTier.closedAll.color
        : road.displayTier.color;
    final depth = t.depthOf(flood);
    final detour = t.detourOf(flood);
    final details = [
      ?flood.routeLabel,
      ?flood.district,
      if (flood.floodType != null) t.type(flood.floodType!),
      if (flood.floodedLengthM != null) '${flood.floodedLengthM} m',
    ].join(' · ');
    final verifiedAt = road.verifiedAt;

    return Card(
      key: ValueKey('flood_road_${road.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              road.roadName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            if (details.isNotEmpty) Text(details),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (!road.isHazard)
                  RoadChip.tier(
                    road.displayTier,
                    label: t.tier(road.displayTier),
                  ),
                RoadTrustBadge(
                  source: road.source,
                  label: t.source(road.source),
                ),
                if (flood.trend != null)
                  RoadChip(
                    label: t.trend(flood.trend!),
                    icon: flood.trend!.icon,
                    color: Colors.blueGrey.shade700,
                  ),
                if (flood.stage != FloodStage.activeFlood)
                  RoadChip(
                    label: t.stage(flood.stage),
                    color: Colors.blueGrey.shade700,
                  ),
              ],
            ),
            if (depth != null) ...[
              const SizedBox(height: 6),
              Text(t.floodWaterDepth(depth)),
            ],
            if (road.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(road.note),
            ],
            if (detour != null) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.alt_route, size: 18, color: Colors.blue),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      detour,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
              verifiedAt == null
                  ? t.nearbyVerificationTimeUnavailable
                  : t.nearbyVerifiedAt(_time(verifiedAt)),
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
            ),
            if (!road.isHazard) _votes(road),
          ],
        ),
      ),
    );
  }

  Widget _votes(BlockedRoad road) {
    final t = floodTexts(context);
    final flood = road.flood;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (flood.stillFloodedVotes + flood.waterRecededVotes > 0)
          Text(
            t.floodVoteCounts(
              '${flood.stillFloodedVotes}',
              '${flood.waterRecededVotes}',
            ),
            style: const TextStyle(fontSize: 12),
          ),
        if (flood.needsRecheck)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: RoadChip.caution(t.floodRecheck),
          ),
        if (_feedback.isSignedIn)
          _VoteButtons(
            // A new road update starts with fresh buttons.
            key: ValueKey('vote_${road.id}_${flood.updatedAt}'),
            road: road,
            feedback: _feedback,
          ),
      ],
    );
  }
}

/// A chip that opens its choices. "All" removes the filter.
class _FilterMenu<T> extends StatelessWidget {
  const _FilterMenu({
    super.key,
    required this.title,
    required this.allLabel,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
  });

  final String title;
  final String allLabel;
  final T? value;
  final List<T> options;
  final String Function(T) labelOf;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = value;
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(onPressed: () => onChanged(null), child: Text(allLabel)),
        for (final option in options)
          MenuItemButton(
            onPressed: () => onChanged(option),
            child: Text(labelOf(option)),
          ),
      ],
      builder: (context, menu, _) => FilterChip(
        label: Text(current == null ? title : '$title: ${labelOf(current)}'),
        selected: current != null,
        showCheckmark: false,
        onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// RQF-341: one answer for each road update.
class _VoteButtons extends StatefulWidget {
  const _VoteButtons({super.key, required this.road, required this.feedback});

  final BlockedRoad road;
  final RoadFeedbackService feedback;

  @override
  State<_VoteButtons> createState() => _VoteButtonsState();
}

class _VoteButtonsState extends State<_VoteButtons> {
  bool _disabled = true;

  @override
  void initState() {
    super.initState();
    _loadVoted();
  }

  Future<void> _loadVoted() async {
    final voted = await widget.feedback.hasVoted(
      widget.road.id,
      widget.road.flood.updatedAt,
    );
    if (mounted) setState(() => _disabled = voted);
  }

  Future<void> _vote(RoadVote vote) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = floodTexts(context);
    setState(() => _disabled = true);
    var result = RoadVoteResult.refused;
    try {
      result = await widget.feedback.vote(
        roadId: widget.road.id,
        roadName: widget.road.roadName,
        updatedAt: widget.road.flood.updatedAt,
        vote: vote,
      );
    } catch (_) {
      // The answer could not even be saved on the phone.
    }
    messenger.showSnackBar(SnackBar(content: Text(roadVoteText(t, result))));
    if (mounted && result == RoadVoteResult.refused) {
      setState(() => _disabled = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = floodTexts(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            key: Key('vote_still_${widget.road.id}'),
            onPressed: _disabled ? null : () => _vote(RoadVote.stillFlooded),
            icon: const Icon(Icons.water),
            label: Text(t.floodVoteStill),
          ),
          OutlinedButton.icon(
            key: Key('vote_receded_${widget.road.id}'),
            onPressed: _disabled ? null : () => _vote(RoadVote.waterReceded),
            icon: const Icon(Icons.check),
            label: Text(t.floodVoteReceded),
          ),
        ],
      ),
    );
  }
}
