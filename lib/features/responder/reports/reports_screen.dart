// ResQFlood | First Responder | Reports: Reports tab (RQF-381)
// RQF-341: flooded roads summary that can be added to the shift briefing.
import 'package:flutter/material.dart';

import '../../../services/analytics_service.dart';
import '../../../services/shift_briefing_service.dart';
import 'widgets/activity_summary_card.dart';
import 'shift_briefing_screen.dart';
import 'widgets/flooded_road_stats_card.dart';
import 'widgets/operational_quality_card.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.analyticsService});

  final AnalyticsService? analyticsService;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late final AnalyticsService _analyticsService =
      widget.analyticsService ?? AnalyticsService();

  StationActivitySummary? _summary;
  bool _loading = true;
  String? _error;

  // RQF-341
  FloodedRoadStats? _roadStats;
  bool _roadsLoading = true;
  FloodedRoadsInsert? _roadsInsert;

  /// 0 shows the figures, 1 shows the AI shift briefing (RQF-383).
  int _section = 0;

  @override
  void initState() {
    super.initState();
    _loadSummary();
    _loadRoadStats();
  }

  Future<void> _refresh() => Future.wait([_loadSummary(), _loadRoadStats()]);

  /// Separate from the station figures, so one can fail without the other.
  Future<void> _loadRoadStats() async {
    if (mounted) setState(() => _roadsLoading = true);
    FloodedRoadStats? stats;
    try {
      stats = await _analyticsService.getFloodedRoadStats();
    } catch (_) {
      // The card shows that the figures are not available.
    }
    if (!mounted) return;
    setState(() {
      _roadStats = stats;
      _roadsLoading = false;
    });
  }

  void _includeInBriefing(FloodedRoadStats stats) {
    setState(() {
      _roadsInsert = FloodedRoadsInsert(
        ShiftBriefingService.floodedRoadsText(stats, DateTime.now()),
      );
      _section = 1;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Flooded roads summary added to the shift briefing.'),
      ),
    );
  }

  Future<void> _loadSummary() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final result = await _analyticsService.getMyStationActivitySummary();

      if (!mounted) return;
      setState(() {
        _summary = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load station activity figures. Please try again.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Figures')),
              ButtonSegment(value: 1, label: Text('Shift briefing')),
            ],
            selected: {_section},
            onSelectionChanged: (value) =>
                setState(() => _section = value.first),
          ),
        ),
        // Both stay alive, so an edited briefing is not lost.
        Expanded(
          child: IndexedStack(
            index: _section,
            children: [
              _buildFigures(context),
              ShiftBriefingScreen(floodedRoads: _roadsInsert),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFigures(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _summary;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Station Activity',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh reports',
                onPressed: _loading ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Text(
            'Overview of requests and operational quality for your station.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            _buildErrorState(theme)
          else if (summary == null)
            _buildNoStationState(theme)
          else ...[
            ActivitySummaryCard(
              receivedCount: summary.receivedCount,
              completedCount: summary.completedCount,
            ),
            const SizedBox(height: 16),
            OperationalQualityCard(
              unassignedCount: summary.unassignedCount,
              pendingCount: summary.pendingCount,
              offlineOriginCount: summary.offlineOriginCount,
              smsCount: summary.smsCount,
              offlineSyncCount: summary.offlineSyncCount,
            ),
            const SizedBox(height: 12),
            Text(
              'Counts requests of your station or its teams. Completed means '
              'rescued. ${summary.unlinkedCount} request(s) have no station '
              'or team yet and are not counted.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FloodedRoadStatsCard(
            stats: _roadStats,
            loading: _roadsLoading,
            onRetry: _loadRoadStats,
            onInclude: _includeInBriefing,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 42,
            color: theme.colorScheme.error,
          ),
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loadSummary,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildNoStationState(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(
            Icons.assured_workload_outlined,
            size: 42,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text('No station assigned', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Your activity figures will appear after your responder account '
            'is linked to a station.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
