// ResQFlood | First Responder | Teams: Teams and resources tab
//
// RQF-360: shows the responder's saved duty status and team.
// RQF-379: real-time active teams monitoring with coverage zone, status, and load.
// RQF-380: team leads can view and update equipment/vehicle inventory.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/team.dart';
import '../../../services/duty_status_service.dart';
import '../../../services/equipment_service.dart';
import '../../../services/team_service.dart';
import 'widgets/equipment_inventory_list.dart';
import 'widgets/team_card.dart';

class TeamsScreen extends StatefulWidget {
  const TeamsScreen({
    super.key,
    this.dutyStatusService,
    this.teamService,
    this.teamsStream,
  });

  final DutyStatusService? dutyStatusService;
  final TeamService? teamService;
  final Stream<List<Team>>? teamsStream;

  @override
  State<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<TeamsScreen> {
  late final DutyStatusService _dutyService =
      widget.dutyStatusService ?? DutyStatusService();
  late final TeamService _teamService = widget.teamService ?? TeamService();
  late final Stream<List<Team>> _teamsStream =
      widget.teamsStream ?? _teamService.watchActiveTeams();
  final EquipmentService _equipmentService = EquipmentService();

  bool _loading = true;
  bool? _onDuty;
  String? _error;
  MyTeamInfo? _team;
  bool _canEditEquipment = false;

  String _selectedStatusFilter = 'all';
  String _selectedZoneFilter = 'All Zones';

  static const List<({String key, String label})> _statusFilters = [
    (key: 'all', label: 'All'),
    (key: 'available', label: 'Available'),
    (key: 'en_route', label: 'En Route'),
    (key: 'on_scene', label: 'On Scene'),
  ];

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
    bool canEdit = false;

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

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        final profile = await Supabase.instance.client
            .from('profiles')
            .select('role')
            .eq('id', userId)
            .maybeSingle();

        final role = profile?['role']?.toString();
        canEdit = role == 'team_lead' || role == 'dispatcher';
      }
    } catch (_) {
      canEdit = false;
    }

    if (!mounted) return;
    setState(() {
      _onDuty = duty;
      _error = error;
      _team = team;
      _canEditEquipment = canEdit;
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
            'Your responder availability, active field units and equipment.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),

          // --- Active Teams Realtime Monitor (RQF-379) ---
          _buildActiveTeamsSection(context, colors, textTheme),
          const SizedBox(height: 16),

          // --- Duty Status Card (RQF-360) ---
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

          // --- My Team Card (RQF-360) ---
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
          const SizedBox(height: 16),

          // --- Equipment Inventory Card (RQF-380) ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.inventory_2_outlined),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Unit Equipment Inventory',
                          style: textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _canEditEquipment
                        ? 'Tap the edit icon to update quantity and availability.'
                        : 'View-only. Only Team Leads can update inventory.',
                    style: textTheme.bodySmall?.copyWith(
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  EquipmentInventoryList(
                    service: _equipmentService,
                    canEdit: _canEditEquipment,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildActiveTeamsSection(
    BuildContext context,
    ColorScheme colors,
    TextTheme textTheme,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: StreamBuilder<List<Team>>(
          stream: _teamsStream,
          builder: (context, snapshot) {
            final allTeams = snapshot.data ?? const <Team>[];
            final zones = <String>{
              'All Zones',
              ...allTeams.map((t) => t.zoneName),
            }.toList();
            final effectiveZone =
                zones.contains(_selectedZoneFilter) ? _selectedZoneFilter : 'All Zones';

            final filteredTeams = allTeams.where((team) {
              final matchesStatus = _selectedStatusFilter == 'all' ||
                  team.normalizedStatus == _selectedStatusFilter;
              final matchesZone =
                  effectiveZone == 'All Zones' || team.zoneName == effectiveZone;
              return matchesStatus && matchesZone;
            }).toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.radar),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Active Teams',
                        style: textTheme.titleMedium,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 8,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Live (${allTeams.length})',
                            style: textTheme.labelSmall?.copyWith(
                              color: colors.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Real-time coverage zone, deployment status, and current load.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),

                // Status Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _statusFilters.map((filter) {
                      final isSelected = _selectedStatusFilter == filter.key;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          key: Key('teams_filter_${filter.key}'),
                          label: Text(filter.label),
                          selected: isSelected,
                          onSelected: (_) {
                            setState(() {
                              _selectedStatusFilter = filter.key;
                            });
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),

                if (zones.length > 2) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: const Key('teams_zone_dropdown'),
                    initialValue: effectiveZone,
                    decoration: const InputDecoration(
                      labelText: 'Coverage Zone',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: zones
                        .map(
                          (zone) => DropdownMenuItem<String>(
                            value: zone,
                            child: Text(zone),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _selectedZoneFilter = value;
                      });
                    },
                  ),
                ],
                const SizedBox(height: 14),

                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (snapshot.hasError && !snapshot.hasData)
                  Text(
                    'Unable to stream active teams right now.',
                    style: TextStyle(color: colors.error),
                  )
                else if (filteredTeams.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      allTeams.isEmpty
                          ? 'No active teams found.'
                          : 'No teams match the selected filters.',
                      key: const Key('teams_empty_text'),
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Column(
                    children: filteredTeams
                        .map((team) => TeamCard(team: team))
                        .toList(),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
