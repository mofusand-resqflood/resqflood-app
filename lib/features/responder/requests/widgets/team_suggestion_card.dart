// ResQFlood | First Responder | Requests: AI team and equipment suggestion
import 'package:flutter/material.dart';
 
import '../../../../models/rescue_case.dart';
import '../../../../models/team.dart';
import '../../../../services/equipment_service.dart';
 
class TeamSuggestionCard extends StatefulWidget {
  final RescueCase rescueCase;
  final List<Team> teams;
 
  /// Tests pass a fake service. In the app this stays null.
  final EquipmentService? service;
 
  const TeamSuggestionCard({
    super.key,
    required this.rescueCase,
    required this.teams,
    this.service,
  });
 
  @override
  State<TeamSuggestionCard> createState() => _TeamSuggestionCardState();
}
 
class _TeamSuggestionCardState extends State<TeamSuggestionCard> {
  late Future<String?> _suggestion;
 
  @override
  void initState() {
    super.initState();
    _suggestion = _load();
  }
 
  @override
  void didUpdateWidget(covariant TeamSuggestionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rescueCase.id != widget.rescueCase.id ||
        oldWidget.teams.length != widget.teams.length) {
      _suggestion = _load();
    }
  }
 
  Future<String?> _load() {
    final service = widget.service ?? EquipmentService();
    return service.suggestTeamForCase(
      widget.rescueCase,
      availableTeamIds: {for (final team in widget.teams) team.id},
    );
  }
 
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _suggestion,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text('Checking available equipment...'),
                ],
              ),
            ),
          );
        }
 
        final suggestedTeamId = snapshot.data;
        Team? suggestedTeam;
        for (final team in widget.teams) {
          if (team.id == suggestedTeamId) {
            suggestedTeam = team;
            break;
          }
        }
 
        if (snapshot.hasError || suggestedTeam == null) {
          return const Card(
            key: Key('suggestion_none'),
            color: Color(0xFFFFF3E0),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.warning_amber_rounded, color: Colors.orange),
              title: Text('No equipped team available'),
              subtitle: Text(
                'Required equipment is unavailable or out of stock. '
                'Choose a team yourself.',
              ),
            ),
          );
        }
 
        return Card(
          key: const Key('suggestion_team'),
          color: const Color(0xFFE3F2FD),
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.auto_awesome, color: Colors.blue),
            title: Text('AI Suggestion: ${suggestedTeam.name}'),
            subtitle: Text(
              'Best match for "${widget.rescueCase.title}" based on '
              'available gear.',
            ),
          ),
        );
      },
    );
  }
}
 