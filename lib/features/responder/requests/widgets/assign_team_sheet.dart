// ResQFlood | First Responder | Requests: Confirm or override assignment
import 'package:flutter/material.dart';
import '../../../../models/team.dart';
import '../../../../services/case_service.dart';

class AssignTeamSheet extends StatefulWidget {
  final String caseId;
  final String caseRef;

  const AssignTeamSheet({super.key, required this.caseId, required this.caseRef});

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
        Navigator.pop(context, true); // Close sheet and return success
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

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      height: 400,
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
          const SizedBox(height: 16),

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
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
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