// ResQFlood | First Responder | Requests: Priority queue
//
// RQF-368: sorted priority queue with Unassigned / Active / Resolved filters
// and offline cache fallback.
// Polished compact cards showing coordinates, headcount, zone/status,
// duplicate / offline indicators and quick actions.
import 'package:flutter/material.dart';

import '../../../models/rescue_case.dart';
import '../../../services/case_service.dart';
import 'case_details_screen.dart';
import 'widgets/assign_team_sheet.dart';
import 'widgets/priority_filter_bar.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({
    super.key,
    this.caseService,
    this.onOpenCase,
  });

  final CaseService? caseService;
  final ValueChanged<RescueCase>? onOpenCase;

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  late final CaseService _service = widget.caseService ?? CaseService();
  String _currentFilter = 'All';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        StreamBuilder<List<RescueCase>>(
          stream: _service.getCases(),
          builder: (context, snapshot) {
            final allCases = snapshot.data ?? const <RescueCase>[];
            final counts = _computeCounts(allCases);

            return PriorityFilterBar(
              selectedFilter: _currentFilter,
              counts: counts,
              onFilterChanged: (filter) {
                setState(() => _currentFilter = filter);
              },
            );
          },
        ),
        const Divider(height: 1),
        Expanded(
          child: StreamBuilder<List<RescueCase>>(
            stream: _service.getCases(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError || !snapshot.hasData) {
                return _buildOfflineList();
              }

              return _buildList(snapshot.data!);
            },
          ),
        ),
      ],
    );
  }

  Map<String, int> _computeCounts(List<RescueCase> all) {
    int unassigned = 0;
    int active = 0;
    int resolved = 0;

    for (final c in all) {
      if (c.status == 'resolved') {
        resolved++;
      } else if (c.assignedTeamId == null) {
        unassigned++;
      } else {
        active++;
      }
    }

    return {
      'All': all.length,
      'Unassigned': unassigned,
      'Active': active,
      'Resolved': resolved,
    };
  }

  Widget _buildOfflineList() {
    return FutureBuilder<List<RescueCase>>(
      future: _service.getCachedCases(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text('No cached cases available.'));
        }
        return _buildList(snapshot.data!, isOffline: true);
      },
    );
  }

  Widget _buildList(List<RescueCase> allCases, {bool isOffline = false}) {
    final filteredCases = allCases.where((c) {
      if (_currentFilter == 'Unassigned') {
        return c.assignedTeamId == null && c.status != 'resolved';
      }
      if (_currentFilter == 'Active') {
        return c.assignedTeamId != null && c.status != 'resolved';
      }
      if (_currentFilter == 'Resolved') {
        return c.status == 'resolved';
      }
      return true;
    }).toList();

    return Column(
      children: [
        if (isOffline)
          Container(
            width: double.infinity,
            color: Colors.orange.shade700,
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            child: const Text(
              'Offline Mode - Showing Cached Cases',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        Expanded(
          child: filteredCases.isEmpty
              ? Center(
            child: Text(
              'No $_currentFilter cases found.',
              style: const TextStyle(color: Colors.grey),
            ),
          )
              : ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: filteredCases.length,
            itemBuilder: (context, index) {
              return _CaseQueueCard(
                rescueCase: filteredCases[index],
                onTap: () => _openCase(filteredCases[index]),
                onAssign: filteredCases[index].assignedTeamId == null
                    ? () => _openAssignSheet(filteredCases[index])
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }

  void _openCase(RescueCase rescueCase) {
    if (widget.onOpenCase != null) {
      widget.onOpenCase!(rescueCase);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CaseDetailsScreen(caseId: rescueCase.id),
      ),
    );
  }

  Future<void> _openAssignSheet(RescueCase rescueCase) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AssignTeamSheet(
        caseId: rescueCase.id,
        caseRef: rescueCase.caseRef,
      ),
    );
  }
}

class _CaseQueueCard extends StatelessWidget {
  const _CaseQueueCard({
    required this.rescueCase,
    required this.onTap,
    this.onAssign,
  });

  final RescueCase rescueCase;
  final VoidCallback onTap;
  final VoidCallback? onAssign;

  Color _priorityColor(String priority) {
    switch (priority) {
      case 'P1':
        return Colors.red.shade700;
      case 'P2':
        return Colors.orange.shade800;
      case 'P3':
        return Colors.blue.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  String _priorityLabel(String priority) {
    switch (priority) {
      case 'P1':
        return 'CRITICAL';
      case 'P2':
        return 'HIGH';
      case 'P3':
        return 'MEDIUM';
      default:
        return 'LOW';
    }
  }

  String _statusLabel(String status) {
    final normalized = status.replaceAll('_', ' ');
    if (normalized.isEmpty) return 'Pending';
    return normalized[0].toUpperCase() + normalized.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final priorityColor = _priorityColor(rescueCase.priority);

    final location = (rescueCase.latitude != null &&
        rescueCase.longitude != null)
        ? '${rescueCase.latitude!.toStringAsFixed(5)}, '
        '${rescueCase.longitude!.toStringAsFixed(5)}'
        : 'Not provided';

    final zone = (rescueCase.waterDepthCategory ?? '').trim().isEmpty
        ? 'Not provided'
        : rescueCase.waterDepthCategory!;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: priorityColor, width: 5),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: priority pill + case ref + status pill
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: priorityColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: priorityColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      '${rescueCase.priority} · ${_priorityLabel(rescueCase.priority)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: priorityColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    rescueCase.caseRef,
                    style: textTheme.labelMedium?.copyWith(
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  _StatusPill(status: rescueCase.status),
                ],
              ),

              const SizedBox(height: 8),

              // Title
              Text(
                rescueCase.title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
              ),

              // Description / Reason if present
              if (rescueCase.description.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  rescueCase.description.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade700,
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // Info grid (Location, Headcount, Zone, Status)
              Row(
                children: [
                  Expanded(
                    child: _infoItem(
                      Icons.location_on_outlined,
                      'Location',
                      location,
                    ),
                  ),
                  Expanded(
                    child: _infoItem(
                      Icons.people_outline,
                      'Headcount',
                      '${rescueCase.headcount} ${rescueCase.headcount == 1 ? 'person' : 'people'}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _infoItem(
                      Icons.map_outlined,
                      'Zone',
                      zone,
                    ),
                  ),
                  Expanded(
                    child: _infoItem(
                      Icons.flag_outlined,
                      'Status',
                      _statusLabel(rescueCase.status),
                    ),
                  ),
                ],
              ),

              // Badges row (duplicate / offline / SMS) + Assign button
              const SizedBox(height: 10),
              Row(
                children: [
                  if (rescueCase.isDuplicate)
                    _badge(
                      icon: Icons.copy,
                      label: 'Duplicate',
                      color: Colors.purple,
                    ),
                  if (rescueCase.isLinkedDuplicate)
                    _badge(
                      icon: Icons.link,
                      label: 'Linked',
                      color: Colors.deepPurple,
                    ),
                  if (rescueCase.isOfflineSync)
                    _badge(
                      icon: Icons.cloud_off,
                      label: 'Offline',
                      color: Colors.orange.shade800,
                    ),
                  if (rescueCase.isSmsOrigin)
                    _badge(
                      icon: Icons.sms_outlined,
                      label: 'SMS',
                      color: Colors.teal,
                    ),
                  const Spacer(),
                  if (onAssign != null)
                    OutlinedButton.icon(
                      onPressed: onAssign,
                      icon: const Icon(Icons.groups_outlined, size: 16),
                      label: const Text('Assign'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Details',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.blueGrey.shade700,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: Colors.blueGrey,
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoItem(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: Colors.grey.shade600),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade500,
                  letterSpacing: 0.4,
                ),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1A1F36),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _badge({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase();
    Color color;
    String label;

    switch (normalized) {
      case 'pending':
        color = Colors.orange.shade800;
        label = 'Pending';
        break;
      case 'assigned':
        color = Colors.purple.shade700;
        label = 'Assigned';
        break;
      case 'in_progress':
      case 'on_the_way':
        color = Colors.blue.shade700;
        label = 'In progress';
        break;
      case 'on_scene':
        color = Colors.amber.shade800;
        label = 'On scene';
        break;
      case 'transporting':
        color = Colors.teal.shade700;
        label = 'Transporting';
        break;
      case 'resolved':
        color = Colors.green.shade700;
        label = 'Resolved';
        break;
      default:
        color = Colors.grey.shade700;
        label = status.replaceAll('_', ' ');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}