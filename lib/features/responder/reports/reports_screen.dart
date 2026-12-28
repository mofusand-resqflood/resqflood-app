import 'package:flutter/material.dart';

import '../../../../services/analytics_service.dart';
import 'widgets/activity_summary_card.dart';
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

  @override
  void initState() {
    super.initState();
    _loadSummary();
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
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            tooltip: 'Refresh reports',
            onPressed: _loading ? null : _loadSummary,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSummary,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Station Activity',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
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
            else if (_summary == null)
              _buildNoStationState(theme)
            else ...[
              ActivitySummaryCard(
                receivedCount: _summary!.receivedCount,
                completedCount: _summary!.completedCount,
              ),
              const SizedBox(height: 16),
              OperationalQualityCard(
                unassignedCount: _summary!.unassignedCount,
                pendingCount: _summary!.pendingCount,
                offlineOriginCount: _summary!.offlineOriginCount,
                smsCount: _summary!.smsCount,
                offlineSyncCount: _summary!.offlineSyncCount,
              ),
              const SizedBox(height: 12),
              Text(
                'Figures include requests assigned to your station. '
                'Completed counts include rescued requests.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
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
