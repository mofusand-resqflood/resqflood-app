// ResQFlood | Shelter Manager | Organisation Profile: Volunteers List (RQF-449)

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../services/org_profile_service.dart';

class VolunteersList extends StatefulWidget {
  const VolunteersList({
    super.key,
    required this.volunteers,
    this.service,
    this.onToggleShift,
    this.onVolunteerUpdated,
    this.nowProvider,
    this.enableAutoRefresh = true,
  });

  final List<OrgVolunteer> volunteers;

  /// Optional service instance (created lazily on toggle if omitted).
  final OrgProfileService? service;

  /// Optional shift toggle override for parent widgets or tests.
  final Future<OrgVolunteer> Function(OrgVolunteer volunteer, bool turnOnShift)?
  onToggleShift;

  /// Called after a volunteer shift state updates successfully.
  final ValueChanged<OrgVolunteer>? onVolunteerUpdated;

  /// Optional clock override for deterministic tests.
  final DateTime Function()? nowProvider;

  /// Refreshes active shift durations every minute while mounted.
  final bool enableAutoRefresh;

  @override
  State<VolunteersList> createState() => _VolunteersListState();
}

class _VolunteersListState extends State<VolunteersList> {
  static const Color _primaryTeal = Color(0xFF147D70);
  static const Color _softGreen = Color(0xFFE8F5E9);

  late List<OrgVolunteer> _volunteers;
  final Set<String> _busyKeys = {};
  VolunteerShiftFilter _filter = VolunteerShiftFilter.all;
  Timer? _ticker;

  DateTime _now() => (widget.nowProvider ?? DateTime.now)();

  String _volunteerKey(OrgVolunteer v) => v.id.isNotEmpty ? v.id : v.name;

  @override
  void initState() {
    super.initState();
    _volunteers = List<OrgVolunteer>.of(widget.volunteers);
    if (widget.enableAutoRefresh) {
      _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted && _volunteers.any((v) => v.isOnShift)) {
          setState(() {});
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant VolunteersList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.volunteers != widget.volunteers) {
      _volunteers = List<OrgVolunteer>.of(widget.volunteers);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatClock(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatShiftRange(DateTime start, DateTime end) {
    final s = start.toLocal();
    final e = end.toLocal();
    final sDate =
        '${s.day.toString().padLeft(2, '0')}/${s.month.toString().padLeft(2, '0')}';
    final eDate =
        '${e.day.toString().padLeft(2, '0')}/${e.month.toString().padLeft(2, '0')}';
    if (s.year == e.year && s.month == e.month && s.day == e.day) {
      return '$sDate ${_formatClock(s)} – ${_formatClock(e)}';
    }
    return '$sDate ${_formatClock(s)} – $eDate ${_formatClock(e)}';
  }

  Future<void> _toggleShift(OrgVolunteer volunteer, bool turnOnShift) async {
    final key = _volunteerKey(volunteer);
    setState(() => _busyKeys.add(key));
    try {
      final OrgVolunteer updated;
      if (widget.onToggleShift != null) {
        updated = await widget.onToggleShift!(volunteer, turnOnShift);
      } else {
        final service = widget.service ?? OrgProfileService();
        updated = turnOnShift
            ? await service.checkInVolunteer(volunteer.id)
            : await service.checkOutVolunteer(volunteer.id);
      }
      if (!mounted) {
        return;
      }
      setState(() {
        final index = _volunteers.indexWhere(
          (v) => volunteer.id.isNotEmpty
              ? v.id == volunteer.id
              : v.name == volunteer.name,
        );
        if (index != -1) {
          _volunteers[index] = updated;
        }
      });
      widget.onVolunteerUpdated?.call(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            turnOnShift
                ? '${volunteer.name} checked in (On Shift).'
                : '${volunteer.name} checked out (Resting).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not update shift: '
            '${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busyKeys.remove(key));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_volunteers.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: Text('No active volunteers found.')),
      );
    }

    final now = _now();
    final activeCount = _volunteers.where((v) => v.isOnShift).length;
    final restingCount = _volunteers.length - activeCount;
    final convoyReadyCount = OrgProfileService.eligibleForConvoy(
      _volunteers,
      now: now,
    ).length;
    final fatiguedCount = activeCount - convoyReadyCount;

    final visible = OrgProfileService.filterByShiftStatus(_volunteers, _filter);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: Text('All (${_volunteers.length})'),
              selected: _filter == VolunteerShiftFilter.all,
              selectedColor: _softGreen,
              onSelected: (_) {
                setState(() => _filter = VolunteerShiftFilter.all);
              },
            ),
            ChoiceChip(
              label: Text('Active ($activeCount)'),
              selected: _filter == VolunteerShiftFilter.active,
              selectedColor: _softGreen,
              onSelected: (_) {
                setState(() => _filter = VolunteerShiftFilter.active);
              },
            ),
            ChoiceChip(
              label: Text('Resting ($restingCount)'),
              selected: _filter == VolunteerShiftFilter.resting,
              selectedColor: _softGreen,
              onSelected: (_) {
                setState(() => _filter = VolunteerShiftFilter.resting);
              },
            ),
          ],
        ),
        if (_filter == VolunteerShiftFilter.active && activeCount > 0) ...[
          const SizedBox(height: 8),
          Text(
            fatiguedCount > 0
                ? 'Ready for convoy: $convoyReadyCount · Needs rotation (12h+): $fatiguedCount'
                : 'Ready for convoy: $convoyReadyCount',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: fatiguedCount > 0 ? Colors.red.shade800 : _primaryTeal,
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: Text('No volunteers match this shift filter.'),
            ),
          )
        else
          ...visible.map((volunteer) {
            final key = _volunteerKey(volunteer);
            final isBusy = _busyKeys.contains(key);
            final canToggle =
                volunteer.id.isNotEmpty || widget.onToggleShift != null;
            final duration = volunteer.activeShiftDurationAt(now);
            final fatigued = volunteer.isFatiguedAt(now);

            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: fatigued ? Colors.red.shade200 : Colors.grey.shade200,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: fatigued
                              ? Colors.red.shade50
                              : _softGreen,
                          child: Text(
                            volunteer.name.trim().isEmpty
                                ? '?'
                                : volunteer.name.trim()[0].toUpperCase(),
                            style: TextStyle(
                              color: fatigued
                                  ? Colors.red.shade800
                                  : _primaryTeal,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                volunteer.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                volunteer.skills.isEmpty
                                    ? 'No skills listed'
                                    : volunteer.skills.join(' · '),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isBusy)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _primaryTeal,
                              ),
                            ),
                          )
                        else
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: volunteer.isOnShift,
                                activeThumbColor: _primaryTeal,
                                onChanged: canToggle
                                    ? (value) => _toggleShift(volunteer, value)
                                    : null,
                              ),
                              Text(
                                volunteer.isOnShift ? 'On Shift' : 'Off Shift',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: volunteer.isOnShift
                                      ? _primaryTeal
                                      : Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _ShiftBadge(
                          label: volunteer.isOnShift ? 'Active' : 'Resting',
                          backgroundColor: volunteer.isOnShift
                              ? _softGreen
                              : Colors.grey.shade200,
                          foregroundColor: volunteer.isOnShift
                              ? _primaryTeal
                              : Colors.grey.shade800,
                        ),
                        if (fatigued)
                          _ShiftBadge(
                            label: 'Fatigue Warning',
                            icon: Icons.warning_amber_rounded,
                            backgroundColor: Colors.red.shade100,
                            foregroundColor: Colors.red.shade900,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (volunteer.isOnShift && duration != null) ...[
                      Text(
                        'Active duration: '
                        '${OrgProfileService.formatShiftDuration(duration)}'
                        ' (since ${_formatClock(volunteer.shiftStartedAt!)})',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade800,
                        ),
                      ),
                      if (fatigued)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Over 12 continuous hours — rotate duty before convoy assignment.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red.shade800,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ] else if (volunteer.shiftStartedAt != null &&
                        volunteer.shiftEndedAt != null)
                      Text(
                        'Last shift: ${_formatShiftRange(volunteer.shiftStartedAt!, volunteer.shiftEndedAt!)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      )
                    else
                      Text(
                        'No shift logged yet.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _ShiftBadge extends StatelessWidget {
  const _ShiftBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
