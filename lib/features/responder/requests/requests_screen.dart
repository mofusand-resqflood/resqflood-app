import 'package:flutter/material.dart';

import '../../../models/rescue_case.dart';
import '../../../services/case_service.dart';
import 'widgets/priority_filter_bar.dart';
import 'widgets/assign_team_sheet.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  final CaseService _service = CaseService();
  String _currentFilter = 'All';
  Stream<List<RescueCase>>? _casesStream;

  @override
  void initState() {
    super.initState();
    try {
      _casesStream = _service.getCases();
    } on AssertionError {
      // Supabase may not be initialized in isolated widget tests.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_casesStream == null) {
      return const Center(child: Text('Requests are temporarily unavailable.'));
    }

    return Column(
      children: [
        PriorityFilterBar(
          selectedFilter: _currentFilter,
          onFilterChanged: (filter) {
            setState(() => _currentFilter = filter);
          },
        ),
        Expanded(
          child: StreamBuilder<List<RescueCase>>(
            stream: _casesStream,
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
      if (_currentFilter == 'Unassigned')
        return c.assignedTeamId == null && c.status != 'resolved';
      if (_currentFilter == 'Active')
        return c.assignedTeamId != null && c.status != 'resolved';
      if (_currentFilter == 'Resolved') return c.status == 'resolved';
      return true;
    }).toList();

    if (filteredCases.isEmpty) {
      return Center(child: Text('No $_currentFilter cases found.'));
    }

    return Column(
      children: [
        if (isOffline)
          Container(
            width: double.infinity,
            color: Colors.orange,
            padding: const EdgeInsets.all(4),
            child: const Text(
              'Offline Mode - Showing Cached Cases',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: filteredCases.length,
            padding: const EdgeInsets.all(16),
            itemBuilder: (context, index) {
              final rescueCase = filteredCases[index];
              return _buildCaseCard(rescueCase);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCaseCard(RescueCase rescueCase) {
    Color priorityColor;
    String priorityLabel;

    switch (rescueCase.priority) {
      case 'P1':
        priorityColor = Colors.red;
        priorityLabel = 'CRITICAL';
        break;
      case 'P2':
        priorityColor = Colors.orange;
        priorityLabel = 'HIGH';
        break;
      case 'P3':
        priorityColor = Colors.blue;
        priorityLabel = 'MEDIUM';
        break;
      default:
        priorityColor = Colors.grey;
        priorityLabel = 'LOW';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: priorityColor.withValues(alpha: 0.3), width: 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (rescueCase.assignedTeamId != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Case is already assigned.')),
            );
            return;
          }
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            builder: (context) => AssignTeamSheet(
              caseId: rescueCase.id,
              caseRef: rescueCase.caseRef,
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: priorityColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      priorityLabel,
                      style: TextStyle(
                        color: priorityColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    rescueCase.caseRef,
                    style: const TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                rescueCase.title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    rescueCase.assignedTeamId == null
                        ? Icons.warning_amber_rounded
                        : Icons.directions_run,
                    size: 16,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    rescueCase.assignedTeamId == null
                        ? 'Unassigned'
                        : 'Active (${rescueCase.status})',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const Spacer(),
                  if (rescueCase.isOfflineSync)
                    const Icon(Icons.cloud_off, size: 16, color: Colors.orange),
                  if (rescueCase.isDuplicate)
                    const Padding(
                      padding: EdgeInsets.only(left: 8.0),
                      child: Icon(Icons.copy, size: 16, color: Colors.purple),
                    ),
                ],
              ),
              // Add a visual cue for RQF-365
              if (rescueCase.assignedTeamId == null) ...[
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'Tap to assign team',
                      style: TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios, size: 10, color: Colors.blue),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
