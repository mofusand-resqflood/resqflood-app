// ResQFlood | First Responder | Home: AI Dispatch Command Card (RQF-364)
import 'package:flutter/material.dart';

import '../../../../services/dispatch_service.dart';

class DispatchCommandCard extends StatefulWidget {
  const DispatchCommandCard({
    super.key,
    this.dispatchService,
    this.initialCases,
    this.initialTeams,
    this.onAssigned,
  });

  final DispatchService? dispatchService;
  final List<DispatchCandidateCase>? initialCases;
  final List<DispatchCandidateTeam>? initialTeams;
  final void Function(String caseId, String teamId, bool isOverride)?
  onAssigned;

  @override
  State<DispatchCommandCard> createState() => _DispatchCommandCardState();
}

class _DispatchCommandCardState extends State<DispatchCommandCard> {
  late final DispatchService _service;
  late List<DispatchCandidateCase>? _remainingCases;
  late List<DispatchCandidateTeam>? _availableTeams;

  DispatchRecommendation? _recommendation;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _service = widget.dispatchService ?? DispatchService();
    _remainingCases = widget.initialCases != null
        ? List<DispatchCandidateCase>.from(widget.initialCases!)
        : null;
    _availableTeams = widget.initialTeams != null
        ? List<DispatchCandidateTeam>.from(widget.initialTeams!)
        : null;
    _loadRecommendation();
  }

  Future<void> _loadRecommendation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final rec = await _service.getNextRecommendation(
        overrideCases: _remainingCases,
        overrideTeams: _availableTeams,
      );
      if (!mounted) return;
      setState(() {
        _recommendation = rec;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _handleAccept() async {
    final rec = _recommendation;
    if (rec == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await _service.acceptRecommendation(
        caseId: rec.targetCase.id,
        teamId: rec.recommendedTeamId,
      );

      widget.onAssigned?.call(rec.targetCase.id, rec.recommendedTeamId, false);

      if (_remainingCases != null) {
        _remainingCases!.removeWhere((c) => c.id == rec.targetCase.id);
      }
      if (_availableTeams != null) {
        _availableTeams!.removeWhere((t) => t.id == rec.recommendedTeamId);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Accepted: ${rec.recommendedTeamName} dispatched to ${rec.targetCase.caseRef}',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
      setState(() => _isSubmitting = false);
      await _loadRecommendation();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _handleOverride() async {
    final rec = _recommendation;
    if (rec == null || _isSubmitting) return;

    final choices = rec.rankedTeams;
    if (choices.isEmpty) return;

    final selectedTeam = await showModalBottomSheet<RankedDispatchTeam>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Override Team for ${rec.targetCase.caseRef}',
                style: Theme.of(sheetContext).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Select an alternative available team:',
                style: Theme.of(sheetContext).textTheme.bodySmall
                    ?.copyWith(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: choices.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final team = choices[index];
                    final isRecommended = team.teamId == rec.recommendedTeamId;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isRecommended
                              ? Colors.blue.shade300
                              : Colors.grey.shade300,
                        ),
                      ),
                      leading: Icon(
                        Icons.groups_rounded,
                        color: isRecommended
                            ? Colors.blue
                            : Colors.grey.shade700,
                      ),
                      title: Text(team.teamName),
                      subtitle: Text(
                        'Score ${team.score} • '
                        '${team.distanceKm != null ? '${team.distanceKm!.toStringAsFixed(1)} km' : 'Station match'} • '
                        '${team.activeCases} active',
                      ),
                      trailing: isRecommended
                          ? const Chip(label: Text('AI Pick'))
                          : const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(sheetContext, team),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selectedTeam == null || !mounted) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await _service.overrideRecommendation(
        caseId: rec.targetCase.id,
        teamId: selectedTeam.teamId,
      );

      widget.onAssigned?.call(rec.targetCase.id, selectedTeam.teamId, true);

      if (_remainingCases != null) {
        _remainingCases!.removeWhere((c) => c.id == rec.targetCase.id);
      }
      if (_availableTeams != null) {
        _availableTeams!.removeWhere((t) => t.id == selectedTeam.teamId);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Override: ${selectedTeam.teamName} assigned to ${rec.targetCase.caseRef}',
          ),
          backgroundColor: Colors.orange.shade800,
        ),
      );
      setState(() => _isSubmitting = false);
      await _loadRecommendation();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Color _priorityColor(String priority) {
    switch (priority.toLowerCase().trim()) {
      case 'critical':
      case 'p1':
        return Colors.red.shade700;
      case 'high':
      case 'p2':
        return Colors.orange.shade800;
      default:
        return Colors.blue.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI Dispatch Command',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_recommendation != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _recommendation!.isRuleFallback
                          ? Colors.amber.shade50
                          : Colors.indigo.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _recommendation!.isRuleFallback
                            ? Colors.amber.shade300
                            : Colors.indigo.shade200,
                      ),
                    ),
                    child: Text(
                      _recommendation!.isRuleFallback
                          ? 'Rule Fallback'
                          : 'AI Recommended',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _recommendation!.isRuleFallback
                            ? Colors.amber.shade900
                            : Colors.indigo.shade900,
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Refresh recommendation',
                  onPressed: _isLoading || _isSubmitting
                      ? null
                      : _loadRecommendation,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_errorMessage != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.red.shade900,
                  ),
                ),
              ),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              )
            else if (_recommendation == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No unassigned rescue requests waiting for dispatch.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.grey.shade600,
                  ),
                ),
              )
            else
              _buildRecommendationBody(context, _recommendation!),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendationBody(
    BuildContext context,
    DispatchRecommendation rec,
  ) {
    final theme = Theme.of(context);
    final priorityColor = _priorityColor(rec.targetCase.priority);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: priorityColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                rec.targetCase.priority.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: priorityColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              rec.targetCase.caseRef,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (rec.targetCase.waterDepthMeters != null)
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  'Depth ${rec.targetCase.waterDepthMeters!.toStringAsFixed(1)}m',
                ),
              ),
            if (rec.hasDuplicates)
              Chip(
                visualDensity: VisualDensity.compact,
                backgroundColor: Colors.orange.shade50,
                side: BorderSide(color: Colors.orange.shade200),
                label: Text(
                  'Cluster: +${rec.duplicateCount} within 75m/3h',
                  style: TextStyle(color: Colors.orange.shade900),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          rec.targetCase.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blueGrey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.blueGrey.shade100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.groups_rounded, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      rec.recommendedTeamName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    'Score ${rec.score}/100',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                rec.reason,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.grey.shade800,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _isSubmitting ? null : _handleAccept,
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Accept'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isSubmitting ? null : _handleOverride,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Override'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
