import 'package:flutter/material.dart';

import '../../../services/duty_status_service.dart';

class TeamsScreen extends StatefulWidget {
  const TeamsScreen({super.key, this.dutyStatusService});

  final DutyStatusService? dutyStatusService;

  @override
  State<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<TeamsScreen> {
  late final DutyStatusService _dutyService =
      widget.dutyStatusService ?? DutyStatusService();

  bool _loading = true;
  bool? _onDuty;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDutyStatus();
  }

  Future<void> _loadDutyStatus() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final status = await _dutyService.getMyDutyStatus();

      if (!mounted) return;

      setState(() {
        _onDuty = status;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _onDuty = null;
        _loading = false;
        _error = 'Unable to load your saved duty status.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _loadDutyStatus,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Team Overview',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Your responder availability and team information.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.badge_outlined),
                      const SizedBox(width: 10),
                      Text(
                        'My Duty Status',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Refresh duty status',
                        onPressed: _loading ? null : _loadDutyStatus,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_error != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_error!, style: TextStyle(color: colors.error)),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _loadDutyStatus,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Icon(
                          _onDuty == true
                              ? Icons.check_circle
                              : Icons.pause_circle,
                          color: _onDuty == true
                              ? colors.primary
                              : colors.outline,
                          size: 32,
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _onDuty == true ? 'On Duty' : 'Off Duty',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              _onDuty == true
                                  ? 'Available for responder assignments'
                                  : 'Currently unavailable for assignments',
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.groups_outlined),
                      const SizedBox(width: 10),
                      Text(
                        'Team Membership',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your team assignment is not available yet. '
                    'A responder-to-team membership record must be '
                    'configured before team details can be displayed.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.info_outline),
                      const SizedBox(width: 10),
                      Text(
                        'Availability Information',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your duty status is saved to your responder account. '
                    'Team dispatch and AI recommendation rules must use '
                    'this saved status before availability can be enforced '
                    'across team recommendations.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
