// ResQFlood | First Responder | Maps: Road details (RQF-378 / RQF-388)
// RQF-341: trust badge, flood details, resident votes and flood status update.
import 'package:flutter/material.dart';

import '../../../../models/road_status.dart';
import '../../../../services/road_status_service.dart';
import '../../../../widgets/road_trust_badge.dart';
import 'flood_status_fields.dart';

class RoadDetailSheet extends StatefulWidget {
  const RoadDetailSheet({
    super.key,
    required this.road,
    required this.onVerify,
    this.onUpdateHazard,
    this.onUpdateFlood,
  });

  final RoadStatus road;
  final Future<void> Function() onVerify;

  /// RQF-388: called when the responder saves hazard tags.
  final Future<void> Function({
  required String hazardType,
  required String severity,
  required String note,
  String? infrastructureTag,
  })? onUpdateHazard;

  /// RQF-341: called when the responder saves the flood status.
  final Future<void> Function(FloodRoadInfo flood)? onUpdateFlood;

  @override
  State<RoadDetailSheet> createState() => _RoadDetailSheetState();
}

class _RoadDetailSheetState extends State<RoadDetailSheet> {
  bool _isVerifying = false;
  bool _isSavingHazard = false;
  bool _isSavingFlood = false;
  late FloodRoadInfo _flood = widget.road.flood;

  late String? _hazardType;
  late String _severity;
  late String? _infrastructureTag;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _hazardType = widget.road.hazardType;
    _severity = widget.road.severity;
    _infrastructureTag = widget.road.infrastructureTag;
    _noteController = TextEditingController(text: widget.road.note);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() => _isVerifying = true);
    try {
      await widget.onVerify();
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _saveFlood() async {
    setState(() => _isSavingFlood = true);
    try {
      await widget.onUpdateFlood!(_flood);
    } finally {
      if (mounted) setState(() => _isSavingFlood = false);
    }
  }

  /// RQF-341: what is known about the flood, and what residents say.
  List<Widget> _floodDetails(RoadStatus road) {
    final flood = road.flood;
    final rows = <(IconData, String, String?)>[
      (Icons.flood_outlined, 'Flood type', flood.floodType?.label),
      (Icons.straighten, 'Water depth', flood.depthLabel),
      (Icons.signpost_outlined, 'Route', flood.routeLabel),
      (Icons.location_city, 'District', flood.district),
      (
        Icons.linear_scale,
        'Flooded length',
        flood.floodedLengthM == null ? null : '${flood.floodedLengthM} m',
      ),
      (Icons.alt_route, 'Detour', flood.detourNote),
      (
        Icons.how_to_vote_outlined,
        'Residents',
        flood.stillFloodedVotes + flood.waterRecededVotes == 0
            ? null
            : '${flood.stillFloodedVotes} still flooded, '
                  '${flood.waterRecededVotes} water receded',
      ),
    ];
    return [
      const SizedBox(height: 12),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          RoadTrustBadge(source: road.source),
          if (flood.trend != null)
            RoadChip(
              label: flood.trend!.label,
              icon: flood.trend!.icon,
              color: Colors.blueGrey.shade700,
            ),
          if (flood.passability != null)
            RoadChip(
              label: 'Stage: ${flood.stage.label}',
              color: Colors.blueGrey.shade700,
            ),
          if (flood.needsRecheck)
            RoadChip.caution(
              'Residents disagree: check this road again',
              key: const Key('road_needs_recheck'),
            ),
        ],
      ),
      for (final (icon, label, value) in rows)
        if (value != null) ...[
          const SizedBox(height: 12),
          _buildDetailRow(icon, label, value),
        ],
    ];
  }

  Widget _floodForm() {
    // The sheet has a coloured box, which would hide the tap effect.
    return Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        key: const Key('flood_update_tile'),
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: widget.road.flood.needsRecheck,
        title: const Text(
          'Update Flood Status',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        children: [
          const SizedBox(height: 8),
          FloodStatusFields(
            initial: widget.road.flood,
            onChanged: (flood) => setState(() => _flood = flood),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('flood_save_button'),
              onPressed: _isSavingFlood ? null : _saveFlood,
              icon: const Icon(Icons.save),
              label: Text(_isSavingFlood ? 'Saving...' : 'Save Flood Status'),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Future<void> _saveHazard() async {
    if (_hazardType == null || _hazardType!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a hazard type.')),
      );
      return;
    }
    if (widget.onUpdateHazard == null) return;

    setState(() => _isSavingHazard = true);
    try {
      await widget.onUpdateHazard!(
        hazardType: _hazardType!,
        severity: _severity,
        note: _noteController.text.trim(),
        infrastructureTag: _infrastructureTag,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Hazard tag saved.'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } on RoadStatusException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.orange),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Offline: hazard update queued.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingHazard = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final road = widget.road;
    final isImpassable = road.isImpassable;
    // RQF-341: older reports and hazards have no passability tier.
    final tier = road.isHazard || road.flood.passability == null
        ? null
        : road.displayTier;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    road.isHazard ? 'HAZARD PIN' : 'ROAD STATUS',
                    style: textTheme.labelLarge?.copyWith(
                      letterSpacing: 1.5,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (road.isVerified)
                    Container(
                      key: const Key('road_verified_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.verified, size: 14, color: Colors.green),
                          const SizedBox(width: 4),
                          Text(
                            'VERIFIED',
                            style: TextStyle(
                              color: Colors.green.shade800,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      key: const Key('road_pending_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Text(
                        'NOT VERIFIED',
                        style: TextStyle(
                          color: Colors.orange.shade900,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                road.roadName,
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                key: const Key('road_passability'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color:
                      tier?.color.withValues(alpha: 0.08) ??
                      (isImpassable ? Colors.red.shade50 : Colors.green.shade50),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        tier?.color ??
                        (isImpassable
                            ? Colors.red.shade300
                            : Colors.green.shade300),
                    width: 2,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      tier?.icon ??
                          (isImpassable ? Icons.block : Icons.check_circle),
                      color:
                          tier?.color ??
                          (isImpassable ? Colors.red : Colors.green),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        road.isHazard
                            ? 'HAZARD: ${road.hazardLabel.toUpperCase()}'
                            : tier?.label ??
                                  (isImpassable ? 'IMPASSABLE' : 'PASSABLE'),
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: tier != null
                              ? Colors.black87
                              : isImpassable
                              ? Colors.red.shade800
                              : Colors.green.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!road.isHazard) ..._floodDetails(road),
              if (road.isHazard) ...[
                const SizedBox(height: 12),
                _buildDetailRow(
                  Icons.report_problem_outlined,
                  'Severity',
                  road.severityLabel,
                ),
                if ((road.infrastructureTag ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    Icons.construction_outlined,
                    'Infrastructure',
                    road.infrastructureLabel,
                  ),
                ],
              ],
              const SizedBox(height: 20),
              _buildDetailRow(Icons.water, 'Water Level', road.waterLevel),
              const SizedBox(height: 12),
              _buildDetailRow(
                Icons.warning_amber_rounded,
                'Obstacles',
                road.obstacle,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                Icons.notes,
                'Notes',
                road.note.isEmpty ? 'No additional notes' : road.note,
              ),

              if (widget.onUpdateFlood != null && !road.isHazard) ...[
                const Divider(height: 32),
                _floodForm(),
              ],

              // RQF-388: hazard tagging/update for responders
              if (widget.onUpdateHazard != null) ...[
                const Divider(height: 32),
                Text(
                  'Tag / Update Hazard',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Do not include victim personal data (names, phone numbers, NRIC, medical details).',
                  style: textTheme.bodySmall?.copyWith(
                    color: Colors.orange.shade900,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('road_hazard_type_${_hazardType ?? "none"}'),
                  initialValue: _hazardType,
                  decoration: const InputDecoration(
                    labelText: 'Hazard Type',
                    border: OutlineInputBorder(),
                  ),
                  items: RoadStatus.hazardTypes
                      .map((type) => DropdownMenuItem(
                    value: type,
                    child: Text(type.replaceAll('_', ' ').toUpperCase()),
                  ))
                      .toList(),
                  onChanged: (v) => setState(() => _hazardType = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('road_severity_$_severity'),
                  initialValue: _severity,
                  decoration: const InputDecoration(
                    labelText: 'Severity',
                    border: OutlineInputBorder(),
                  ),
                  items: RoadStatus.severities
                      .map((sev) => DropdownMenuItem(
                    value: sev,
                    child: Text(sev.toUpperCase()),
                  ))
                      .toList(),
                  onChanged: (v) => setState(() => _severity = v ?? 'medium'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  key: ValueKey(
                    'road_infra_${_infrastructureTag ?? "none"}',
                  ),
                  initialValue: _infrastructureTag,
                  decoration: const InputDecoration(
                    labelText: 'Infrastructure Tag',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None'),
                    ),
                    ...RoadStatus.infrastructureTags.map(
                          (tag) => DropdownMenuItem<String?>(
                        value: tag,
                        child: Text(tag.replaceAll('_', ' ').toUpperCase()),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _infrastructureTag = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Hazard Note',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    key: const Key('road_save_hazard_button'),
                    onPressed: _isSavingHazard ? null : _saveHazard,
                    icon: _isSavingHazard
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.warning_amber_rounded),
                    label: Text(
                      _isSavingHazard ? 'Saving...' : 'Save Hazard Tag',
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 24),
              if (!road.isVerified)
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    key: const Key('road_verify_button'),
                    onPressed: _isVerifying ? null : _verify,
                    icon: _isVerifying
                        ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.verified_user),
                    label: Text(
                      _isVerifying ? 'Verifying...' : 'Verify Report',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.blue.shade800,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                )
              else if (widget.onUpdateHazard == null)
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    label: const Text(
                      'Close',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade500),
        const SizedBox(width: 12),
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3),
          ),
        ),
      ],
    );
  }
}