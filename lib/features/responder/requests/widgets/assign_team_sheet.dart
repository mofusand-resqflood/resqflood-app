// ResQFlood | First Responder | Requests: Confirm or override assignment
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../models/team.dart';
import '../../../../models/rescue_case.dart';
import '../../../../services/case_service.dart';
import 'team_suggestion_card.dart';

class AssignTeamSheet extends StatefulWidget {
  final String caseId;
  final String caseRef;

  /// Tests pass a fake service. The app uses the real one.
  final CaseService? caseService;

  const AssignTeamSheet({
    super.key,
    required this.caseId,
    required this.caseRef,
    this.caseService,
  });

  @override
  State<AssignTeamSheet> createState() => _AssignTeamSheetState();
}

class _AssignTeamSheetState extends State<AssignTeamSheet> {
  late final CaseService _service = widget.caseService ?? CaseService();

  bool _isLoading = true;
  bool _isAssigning = false;
  List<Team> _teams = [];
  RescueCase? _rescueCase;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      // Fetch the case so AI suggestion knows its title/category
      RescueCase? rescueCase;
      try {
        final row = await Supabase.instance.client
            .from('cases')
            .select()
            .eq('id', widget.caseId)
            .maybeSingle();

        if (row != null) {
          rescueCase = RescueCase.fromJson(row);
        }
      } catch (_) {
        // Fallback below if case fetch fails
      }

      rescueCase ??= RescueCase(
        id: widget.caseId,
        caseRef: widget.caseRef,
        title: '',
        priority: 'P3',
        status: 'pending',
        isDuplicate: false,
        isOfflineSync: false,
        createdAt: DateTime.now(),
      );

      final teams = await _service.getAvailableTeams();

      if (mounted) {
        setState(() {
          _rescueCase = rescueCase;
          _teams = teams;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.all(16),
        height: 520,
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

            if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),

            if (_isLoading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else ...[
              // 👇 AI SUGGESTION CONNECTED TO EQUIPMENT AVAILABILITY 👇
              if (_rescueCase != null)
                TeamSuggestionCard(
                  rescueCase: _rescueCase!,
                  teams: _teams,
                  onAcceptTeam: _isAssigning
                      ? null
                      : (teamId) {
                          for (final team in _teams) {
                            if (team.id == teamId) {
                              _assign(team);
                              return;
                            }
                          }
                        },
                ),
              const SizedBox(height: 12),
              Expanded(
                child: _teams.isEmpty
                    ? const Center(child: Text('No available teams found.'))
                    : ListView.builder(
                        itemCount: _teams.length,
                        itemBuilder: (context, index) {
                          final team = _teams[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: const Icon(
                                Icons.groups,
                                color: Colors.blue,
                              ),
                              title: Text(team.name),
                              subtitle: Text('Zone: ${team.zoneName}'),
                              trailing: _isAssigning
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : FilledButton(
                                      onPressed: _isAssigning
                                          ? null
                                          : () => _assign(team),
                                      child: const Text('Assign'),
                                    ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
