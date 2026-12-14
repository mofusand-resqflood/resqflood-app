import 'package:flutter/material.dart';
import '../../../../models/rescue_case.dart';
import '../../../../models/team.dart';
import '../../../../services/equipment_service.dart';

class TeamSuggestionCard extends StatelessWidget {
  final RescueCase rescueCase;
  final List<Team> teams;

  const TeamSuggestionCard({
    super.key,
    required this.rescueCase,
    required this.teams,
  });

  @override
  Widget build(BuildContext context) {
    final equipmentService = EquipmentService();

    return FutureBuilder<String?>(
      future: equipmentService.suggestTeamForCase(rescueCase),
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
        for (final team in teams) {
          if (team.id == suggestedTeamId) {
            suggestedTeam = team;
            break;
          }
        }

        if (suggestedTeam == null) {
          return const Card(
            color: Color(0xFFFFF3E0),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.warning_amber_rounded, color: Colors.orange),
              title: Text('No equipped team available'),
              subtitle: Text(
                'Required equipment is unavailable or out of stock.',
              ),
            ),
          );
        }

        return Card(
          color: const Color(0xFFE3F2FD),
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.auto_awesome, color: Colors.blue),
            title: Text('AI Suggestion: ${suggestedTeam.name}'),
            subtitle: Text(
              'Best match for "${rescueCase.title}" based on available gear.',
            ),
          ),
        );
      },
    );
  }
}