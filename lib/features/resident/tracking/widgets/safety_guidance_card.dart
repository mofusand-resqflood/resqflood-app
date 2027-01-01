import 'package:flutter/material.dart';

import '../../../../models/sos_request.dart';
import '../../../../services/safety_guidance_service.dart';

class SafetyGuidanceCard extends StatefulWidget {
  const SafetyGuidanceCard({super.key, this.request, this.service});

  final SosRequest? request;
  final SafetyGuidanceService? service;

  @override
  State<SafetyGuidanceCard> createState() => _SafetyGuidanceCardState();
}

class _SafetyGuidanceCardState extends State<SafetyGuidanceCard> {
  late final SafetyGuidanceService _service;
  SafetyGuidancePlan? _plan;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? SafetyGuidanceService.instance;
    _initPlan();
  }

  @override
  void didUpdateWidget(covariant SafetyGuidanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request?.id != widget.request?.id) {
      _initPlan();
    }
  }

  Future<void> _initPlan() async {
    setState(() => _isLoading = true);
    final loaded = await _service.loadOrCreatePlan(request: widget.request);
    if (!mounted) return;
    setState(() {
      _plan = loaded;
      _isLoading = false;
    });
  }

  Future<void> _toggleVictimType(VictimType type) async {
    final current = _plan;
    if (current == null) return;
    final next = Set<VictimType>.from(current.victimTypes);
    if (next.contains(type)) {
      next.remove(type);
    } else {
      next.add(type);
    }
    final updated = await _service.updateSituation(current, victimTypes: next);
    if (!mounted) return;
    setState(() => _plan = updated);
  }

  Future<void> _selectWaterDepth(GuidanceWaterDepth depth) async {
    final current = _plan;
    if (current == null) return;
    final isSame = current.waterDepth == depth;
    final updated = await _service.updateSituation(
      current,
      waterDepth: isSame ? null : depth,
      clearWaterDepth: isSame,
    );
    if (!mounted) return;
    setState(() => _plan = updated);
  }

  Future<void> _toggleChecklistItem(String itemId) async {
    final current = _plan;
    if (current == null) return;
    final updated = await _service.toggleItem(current, itemId);
    if (!mounted) return;
    setState(() => _plan = updated);
  }

  Future<void> _switchLanguage(String languageCode) async {
    final current = _plan;
    if (current == null || current.languageCode == languageCode) return;
    final updated = await _service.setLanguage(current, languageCode);
    if (!mounted) return;
    setState(() => _plan = updated);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = _plan;
    final lang = plan?.languageCode ?? 'en';

    final completedCount = plan == null
        ? 0
        : plan.items.where((item) => plan.checkedIds.contains(item.id)).length;
    final totalCount = plan?.items.length ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.health_and_safety_outlined,
                  color: Colors.blue,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lang == 'ms'
                            ? 'PANDUAN KESELAMATAN AI'
                            : 'AI SAFETY GUIDANCE',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        lang == 'ms'
                            ? 'Disimpan luar talian • $completedCount/$totalCount selesai'
                            : 'Saved offline • $completedCount/$totalCount completed',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment<String>(value: 'en', label: Text('EN')),
                    ButtonSegment<String>(value: 'ms', label: Text('BM')),
                  ],
                  selected: {lang},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      _switchLanguage(selection.first);
                    }
                  },
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),

            if (_isLoading || plan == null) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
            ] else ...[
              const SizedBox(height: 14),
              Text(
                lang == 'ms'
                    ? 'Situasi anda (ketik untuk kemas kini senarai):'
                    : 'Your situation (tap to tailor checklist):',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),

              // Victim type filter chips (Elderly, Child, Pet, Medical)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: VictimType.values.map((type) {
                  final selected = plan.victimTypes.contains(type);
                  return FilterChip(
                    label: Text(type.label(lang)),
                    selected: selected,
                    onSelected: (_) => _toggleVictimType(type),
                    visualDensity: VisualDensity.compact,
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),

              // Water depth selector chips
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: GuidanceWaterDepth.values.map((depth) {
                  final selected = plan.waterDepth == depth;
                  return ChoiceChip(
                    label: Text(depth.label(lang)),
                    selected: selected,
                    onSelected: (_) => _selectWaterDepth(depth),
                    visualDensity: VisualDensity.compact,
                  );
                }).toList(),
              ),

              const Divider(height: 24),

              // Safety checklist items with tick boxes
              ...plan.items.map((item) {
                final checked = plan.checkedIds.contains(item.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _toggleChecklistItem(item.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: item.isUrgent && !checked
                            ? Colors.orange.shade50
                            : null,
                        borderRadius: BorderRadius.circular(8),
                        border: item.isUrgent && !checked
                            ? Border.all(color: Colors.orange.shade200)
                            : null,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 24,
                            width: 24,
                            child: Checkbox(
                              value: checked,
                              onChanged: (_) => _toggleChecklistItem(item.id),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.text(lang),
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.35,
                                decoration: checked
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: checked
                                    ? Colors.grey.shade600
                                    : theme.textTheme.bodyMedium?.color,
                                fontWeight: item.isUrgent && !checked
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
