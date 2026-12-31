// ResQFlood | First Responder | Reports: Reports tab (RQF-381 / RQF-382)
// RQF-341: flooded roads summary that can be added to the shift briefing.
import 'package:flutter/material.dart';

import '../../../services/analytics_service.dart';
import '../../../services/shift_briefing_service.dart';
import 'widgets/activity_summary_card.dart';
import 'widgets/operational_quality_card.dart';
import 'widgets/area_performance_table.dart';
import 'widgets/team_performance_table.dart';
import 'shift_briefing_screen.dart';
import 'widgets/flooded_road_stats_card.dart';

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
  List<AreaPerformance> _areas = [];
  List<TeamPerformance> _teams = [];

  bool _summaryLoading = true;
  bool _performanceLoading = true;
  String? _summaryError;
  String? _performanceError;

  String _range = 'today';
  int _loadToken = 0;
  // RQF-341
  FloodedRoadStats? _roadStats;
  bool _roadsLoading = true;
  FloodedRoadsInsert? _roadsInsert;

  int _section = 0;

  @override
  void initState() {
    super.initState();
    _loadSummary();
    _loadPerformance();
    _loadRoadStats();
  }

  /// RQF-341: separate from the other figures, so one can fail alone.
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
        _summaryLoading = true;
        _summaryError = null;
      });
    }

    try {
      final result = await _analyticsService.getMyStationActivitySummary();

      if (!mounted) return;
      setState(() {
        _summary = result;
        _summaryLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _summaryError =
            'Unable to load station activity figures. Please try again.';
        _summaryLoading = false;
      });
    }
  }

  Future<void> _loadPerformance() async {
    final token = ++_loadToken;

    setState(() {
      _performanceLoading = true;
      _performanceError = null;
    });

    try {
      final results = await Future.wait<Object>([
        _analyticsService.getMyStationAreaPerformance(range: _range),
        _analyticsService.getMyStationTeamPerformance(range: _range),
      ]);

      if (!mounted || token != _loadToken) return;

      setState(() {
        _areas = results[0] as List<AreaPerformance>;
        _teams = results[1] as List<TeamPerformance>;
        _performanceLoading = false;
      });
    } catch (_) {
      if (!mounted || token != _loadToken) return;

      setState(() {
        _performanceError =
            'Unable to load performance reports. Please try again.';
        _performanceLoading = false;
      });
    }
  }

  Future<void> _refresh() async {
    await Future.wait([
      _loadSummary(),
      _loadPerformance(),
      _loadRoadStats(),
    ]);
  }

  void _changeRange(String range) {
    if (range == _range) return;

    setState(() {
      _range = range;
    });

    _loadPerformance();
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
            onSelectionChanged: (value) {
              setState(() => _section = value.first);
            },
          ),
        ),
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
    final colors = theme.colorScheme;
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
                onPressed: _summaryLoading || _performanceLoading
                    ? null
                    : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Text(
            'Overview of requests and operational quality for your station.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          if (_summaryLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_summaryError != null)
            _buildSummaryErrorState(theme)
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
                color: colors.onSurfaceVariant,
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
          const SizedBox(height: 28),
          Text(
            'Performance Reports',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Text('Reporting Period', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            key: const ValueKey('reports_range_filter'),
            segments: const [
              ButtonSegment<String>(
                value: 'today',
                label: Text('Today'),
                icon: Icon(Icons.today_outlined),
              ),
              ButtonSegment<String>(
                value: 'this_shift',
                label: Text('This Shift'),
                icon: Icon(Icons.schedule),
              ),
            ],
            selected: {_range},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                _changeRange(selection.first);
              }
            },
          ),
          const SizedBox(height: 8),
          Text(
            _range == 'today'
                ? 'From midnight Malaysia time until now.'
                : 'Current 8-hour shift: 06:00 to 14:00, 14:00 to 22:00, '
                      'or 22:00 to 06:00 (Malaysia time).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Case totals and median response times use cases received during '
            'the selected period. Current team load includes all active '
            'assigned cases.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          if (_performanceLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(
                  key: ValueKey('reports_loading'),
                ),
              ),
            )
          else if (_performanceError != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 36,
                      color: colors.error,
                    ),
                    const SizedBox(height: 12),
                    Text(_performanceError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const ValueKey('reports_retry_button'),
                      onPressed: _loadPerformance,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            AreaPerformanceTable(areas: _areas),
            const SizedBox(height: 16),
            TeamPerformanceTable(teams: _teams),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSummaryErrorState(ThemeData theme) {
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
            _summaryError!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loadSummary,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry station activity'),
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
