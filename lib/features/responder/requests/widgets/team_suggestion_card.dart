// ResQFlood | First Responder | Requests: AI team and equipment suggestion (RQF-372)
import 'package:flutter/material.dart';
import '../../../../models/rescue_case.dart';
import '../../../../models/team.dart';
import '../../../../services/dispatch_service.dart';

class TeamSuggestionCard extends StatefulWidget {
  final RescueCase rescueCase;
  final List<Team> availableTeams;
  final ValueChanged<String>? onAcceptTeam;
  final DispatchService? dispatchService;

  const TeamSuggestionCard({
    super.key,
    required this.rescueCase,
    this.availableTeams = const [],
    this.onAcceptTeam,
    this.dispatchService,
  });

  @override
  State<TeamSuggestionCard> createState() => _TeamSuggestionCardState();
}

class _TeamSuggestionCardState extends State<TeamSuggestionCard> {
  late final DispatchService _service;
  DispatchRecommendation? _recommendation;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.dispatchService ?? DispatchService();
    _loadSuggestion();
  }

  @override
  void didUpdateWidget(covariant TeamSuggestionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rescueCase.id != widget.rescueCase.id ||
        oldWidget.availableTeams.length != widget.availableTeams.length) {
      _loadSuggestion();
    }
  }

  Future<void> _loadSuggestion() async {
    setState(() => _isLoading = true);
    final result = await _service.getRecommendation(
      rescueCase: widget.rescueCase,
      availableTeams: widget.availableTeams,
    );
    if (mounted) {
      setState(() {
        _recommendation = result;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rec = _recommendation;
    final isBoat = rec?.equipmentType == 'Fibre Rescue Boat';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: _isLoading
          ? const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Text(
                  'Evaluating depth, headcount & equipment...',
                  style: TextStyle(fontSize: 13, color: Color(0xFF1E3A8A)),
                ),
              ],
            )
          : rec == null
              ? const SizedBox.shrink()
              : Column(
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: rec.isAiGenerated
                                ? const Color(0xFFDBEAFE)
                                : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            rec.isAiGenerated ? 'AI + Inventory' : 'Rule Fallback',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: rec.isAiGenerated
                                  ? const Color(0xFF1D4ED8)
                                  : const Color(0xFF475569),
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
                            icon: Icons.groups_rounded,
                            label: 'Suggested Unit',
                            value: rec.recommendedTeamName,
                            subValue: rec.recommendedTeamZone,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _InfoChip(
                            icon: isBoat
                                ? Icons.directions_boat_filled_rounded
                                : Icons.airport_shuttle_rounded,
                            label: 'Equipment',
                            value: rec.equipmentType,
                            subValue: rec.availableQuantity > 0
                                ? '${rec.availableQuantity} available'
                                : (rec.equipmentAvailable
                                    ? 'Ready'
                                    : 'Check stock'),
                          ),
                        ),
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
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: Color(0xFF2563EB),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              rec.reason,
                              style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.35,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (rec.recommendedTeamId != null &&
                        widget.onAcceptTeam != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () =>
                              widget.onAcceptTeam!(rec.recommendedTeamId!),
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
  final String subValue;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.subValue,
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
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subValue,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }
}
