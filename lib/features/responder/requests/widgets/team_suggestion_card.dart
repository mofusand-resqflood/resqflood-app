// ResQFlood | First Responder | Requests: AI team and equipment suggestion
//
// RQF-372: for a case, suggests a unit and an equipment type (Fibre Rescue
// Boat or 4WD Truck) from water depth, headcount and the unit inventory, and
// shows the reason. If the AI function fails, simple rules give the answer.
import 'package:flutter/material.dart';

import '../../../../models/rescue_case.dart';
import '../../../../models/team.dart';
import '../../../../services/dispatch_service.dart';
import '../../../../services/equipment_service.dart';

class TeamSuggestionCard extends StatefulWidget {
  final RescueCase rescueCase;
  final List<Team> teams;

  /// Called with the suggested team id when the responder accepts.
  final ValueChanged<String>? onAcceptTeam;

  /// Tests pass fakes. In the app both stay null.
  final DispatchService? dispatchService;
  final EquipmentService? equipmentService;

  const TeamSuggestionCard({
    super.key,
    required this.rescueCase,
    required this.teams,
    this.onAcceptTeam,
    this.dispatchService,
    this.equipmentService,
  });

  @override
  State<TeamSuggestionCard> createState() => _TeamSuggestionCardState();
}

class _TeamSuggestionCardState extends State<TeamSuggestionCard> {
  late Future<DispatchRecommendation?> _suggestion;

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

  Future<DispatchRecommendation?> _load() async {
    if (widget.teams.isEmpty) return null;

    // A missing inventory must not block the suggestion: the rules then say
    // that stock was not checked.
    var equipment = <DispatchEquipment>[];
    try {
      final items = await (widget.equipmentService ?? EquipmentService())
          .watchEquipment()
          .first
          .timeout(const Duration(seconds: 8));
      equipment = [
        for (final item in items) DispatchEquipment.fromEquipmentItem(item),
      ];
    } catch (_) {
      equipment = <DispatchEquipment>[];
    }

    try {
      return await (widget.dispatchService ?? DispatchService())
          .recommendForCase(
            targetCase: DispatchService.candidateFromRescueCase(
              widget.rescueCase,
            ),
            teams: DispatchService.candidateTeamsFromTeams(widget.teams),
            equipment: equipment,
          );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DispatchRecommendation?>(
      future: _suggestion,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            key: Key('suggestion_loading'),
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
                  Expanded(
                    child: Text('Checking depth, headcount and equipment...'),
                  ),
                ],
              ),
            ),
          );
        }

        final rec = snapshot.data;
        if (rec == null) {
          return const Card(
            key: Key('suggestion_none'),
            color: Color(0xFFFFF3E0),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.warning_amber_rounded, color: Colors.orange),
              title: Text('No suggestion available'),
              subtitle: Text('Choose a team yourself from the list below.'),
            ),
          );
        }
        return _buildSuggestion(rec);
      },
    );
  }

  Widget _buildSuggestion(DispatchRecommendation rec) {
    final equipment = rec.equipment;
    final isBoat = equipment?.type == DispatchService.boatType;

    String stockLabel() {
      if (equipment == null || !equipment.checked) return 'Stock not checked';
      if (equipment.available) return '${equipment.quantity} available';
      return 'Check stock';
    }

    return Container(
      key: const Key('suggestion_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome,
                size: 18,
                color: Color(0xFF1D4ED8),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Suggested Dispatch',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
              ),
              Container(
                key: const Key('suggestion_source'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: rec.isRuleFallback
                      ? const Color(0xFFE2E8F0)
                      : const Color(0xFFDBEAFE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  rec.isRuleFallback ? 'Rule fallback' : 'AI',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _InfoChip(
                  key: const Key('suggestion_unit'),
                  icon: Icons.groups_rounded,
                  label: 'Suggested unit',
                  value: rec.recommendedTeamName,
                ),
              ),
              if (equipment != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _InfoChip(
                    key: const Key('suggestion_equipment'),
                    icon: isBoat
                        ? Icons.directions_boat_filled_rounded
                        : Icons.local_shipping_rounded,
                    label: 'Equipment',
                    value: equipment.type,
                    subValue: stockLabel(),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            child: Text(
              rec.reason,
              key: const Key('suggestion_reason'),
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: Color(0xFF1E293B),
              ),
            ),
          ),
          if (widget.onAcceptTeam != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('suggestion_accept'),
                onPressed: () => widget.onAcceptTeam!(rec.recommendedTeamId),
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: Text('Assign ${rec.recommendedTeamName}'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? subValue;

  const _InfoChip({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.subValue,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: const Color(0xFF1D4ED8)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          if (subValue != null) ...[
            const SizedBox(height: 2),
            Text(
              subValue!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
            ),
          ],
        ],
      ),
    );
  }
}
