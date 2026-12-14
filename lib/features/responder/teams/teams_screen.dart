// ResQFlood | First Responder | Teams: Teams and resources tab
//
// RQF-360: shows the responder's saved duty status and team.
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
  MyTeamInfo? _team;
 
  @override
  void initState() {
    super.initState();
    _load();
  }
 
  Future<void> _load() async {
    if (mounted && !_loading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
 
    bool? duty;
    String? error;
    MyTeamInfo? team;
 
    try {
      duty = await _dutyService.getMyDutyStatus();
    } catch (_) {
      error = 'Unable to load your saved duty status.';
    }
 
    try {
      team = await _dutyService.getMyTeam();
    } catch (_) {
      // The team card shows "not assigned" when it cannot be loaded.
    }
 
    if (!mounted) return;
    setState(() {
      _onDuty = duty;
      _error = error;
      _team = team;
      _loading = false;
    });
  }
 
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
 
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Team Overview', style: textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'Your responder availability and team.',
            style: textTheme.bodyMedium,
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
                      Text('My Duty Status', style: textTheme.titleMedium),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Refresh',
                        onPressed: _loading ? null : _load,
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
                          onPressed: _load,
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _onDuty == true ? 'On Duty' : 'Off Duty',
                                key: const Key('teams_duty_text'),
                                style: textTheme.titleLarge,
                              ),
                              Text(
                                _onDuty == true
                                    ? 'Available for assignments'
                                    : 'Not available for assignments',
                              ),
                            ],
                          ),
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
                      Text('My Team', style: textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _loading
                        ? 'Loading...'
                        : _team == null
                            ? 'You are not assigned to a team yet.'
                            : _team!.teamName,
                    key: const Key('teams_team_text'),
                  ),
                  if (!_loading &&
                      _team != null &&
                      _team!.stationName.isNotEmpty)
                    Text(_team!.stationName),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
 