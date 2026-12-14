// ResQFlood | First Responder | Requests: Confirm or override assignment
import 'package:flutter/material.dart';
import '../../../../models/rescue_case.dart';
import '../../../../models/team.dart';
import '../../../../services/case_service.dart';
import 'team_suggestion_card.dart';

class AssignTeamSheet extends StatefulWidget {
  final String caseId;
  final String caseRef;
  final RescueCase? rescueCase;

  const AssignTeamSheet({
    super.key,
    required this.caseId,
    required this.caseRef,
    this.rescueCase,
  });

  @override
  State<AssignTeamSheet> createState() => _AssignTeamSheetState();
}

class _AssignTeamSheetState extends State<AssignTeamSheet> {
  final CaseService _service = CaseService();
  bool _isLoading = true;
  bool _isAssigning = false;
  List<Team> _teams = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadTeams();
  }

  Future<void> _loadTeams() async {
    try {
      final teams = await _service.getAvailableTeams();
      if (mounted) {
        setState(() {
          _teams = teams;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _assign(Team team) async {
    setState(() {
      _isAssigning = true;
      _errorMessage = null;
    });

    try {
      await _service.assignTeam(caseId: widget.caseId, teamId: team.id);

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${team.name} assigned to ${widget.caseRef}'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isAssigning = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  RescueCase get _effectiveCase =>
      widget.rescueCase ??
      RescueCase(
        id: widget.caseId,
        caseRef: widget.caseRef,
        title: widget.caseRef,
        priority: 'P2',
        status: 'pending',
        isDuplicate: false,
        isOfflineSync: false,
        createdAt: DateTime.now(),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Assign Team to ${widget.caseRef}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TeamSuggestionCard(
            rescueCase: _effectiveCase,
            availableTeams: _teams,
            onAcceptTeam: _isAssigning
                ? null
                : (teamId) {
                    final match = _teams.where((t) => t.id == teamId).firstOrNull;
                    if (match != null) {
                      _assign(match);
                    }
                  },
          ),
          const SizedBox(height: 12),

          if (_errorMessage != null)
            Container(
              padding: const EdgeInsets.all(8),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
            ),

          const Text(
            'Available Teams',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black54),
          ),
          const SizedBox(height: 6),

          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_teams.isEmpty)
            const Expanded(child: Center(child: Text('No available teams found.')))
          else
            Expanded(
              child: ListView.builder(
                itemCount: _teams.length,
                itemBuilder: (context, index) {
                  final team = _teams[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.groups, color: Colors.blue),
                      title: Text(team.name),
                      subtitle: Text('Zone: ${team.zoneName}'),
                      trailing: _isAssigning
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : FilledButton(
                              onPressed: _isAssigning ? null : () => _assign(team),
                              child: const Text('Assign'),
                            ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
