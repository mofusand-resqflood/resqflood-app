import 'package:flutter/material.dart';

import '../../../models/rescue_case.dart';
import '../../../services/case_service.dart';
import 'widgets/priority_filter_bar.dart';
import 'widgets/case_summary_card.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key, this.caseService});

  /// Tests pass a fake service. The app uses the real one.
  final CaseService? caseService;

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
        PriorityFilterBar(
          selectedFilter: _currentFilter,
          onFilterChanged: (filter) {
            setState(() => _currentFilter = filter);
          },
        ),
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
              return CaseSummaryCard(
                rescueCase: filteredCases[index],
              );
            },
          ),
        ),
      ],
    );
  }
}
