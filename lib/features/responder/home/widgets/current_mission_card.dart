// ResQFlood | First Responder | Home: Active mission
//
// RQF-362: shows the responder's current mission (case ID, address, ETA,
// resident tracking step) with the ordered status buttons underneath.
// RQF-385: with no signal, the cached mission is shown instead, including
// status updates still waiting in the offline queue.
// RQF-389: quick ETA delay broadcast button.
// RQF-446: one-tap tactical alerts to the station Live Alerts feed.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/last_updated_label.dart';
import '../../../../models/live_alert.dart';
import '../../../../services/live_alerts_service.dart';
import '../../../../services/local_database.dart';
import '../../../../services/location_broadcast_service.dart';
import '../../../../services/mission_service.dart';
import '../../../../services/offline_queue_service.dart';
import '../../../../services/sync_service.dart';
import 'mission_status_buttons.dart';

class CurrentMissionCard extends StatefulWidget {
  const CurrentMissionCard({
    super.key,
    required this.broadcastService,
    this.missionService,
    this.requestId,
    this.cachedMissionLoader,
    this.tacticalAlertSender,
  });

  final LocationBroadcastService broadcastService;

  /// Defaults to a Supabase-backed [MissionService].
  final MissionService? missionService;

  /// Optional: load this mission instead of the newest assigned one.
  final String? requestId;

  /// RQF-385: reads the cached mission row when the server cannot be
  /// reached. Defaults to [SyncService.cachedMissionRow].
  final Future<Map<String, dynamic>?> Function(String? requestId)?
  cachedMissionLoader;

  /// RQF-446: tests pass a fake. The app sends through Supabase.
  final TacticalAlertSender? tacticalAlertSender;

  @override
  State<CurrentMissionCard> createState() => _CurrentMissionCardState();
}

class _CurrentMissionCardState extends State<CurrentMissionCard> {
  late final MissionService _missionService;
  CurrentMission? _mission;
  bool _loading = true;
  String? _loadError;
  bool _fromCache = false;

  /// RQF-450: when this phone got the mission and its ETA.
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _missionService = widget.missionService ?? MissionService();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      var mission = await _missionService.fetchCurrentMission(
        requestId: widget.requestId,
      );
      // RQF-385: keep showing a step this phone queued but has not sent.
      if (mission != null && widget.cachedMissionLoader == null) {
        try {
          final status = await OfflineQueueService.instance
              .effectiveMissionStatus(mission.requestId, mission.status);
          mission = mission.copyWith(status: status);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _mission = mission;
        _fromCache = false;
        _updatedAt = DateTime.now();
      });
    } catch (_) {
      // RQF-385: no signal, fall back to the cached mission.
      Map<String, dynamic>? row;
      try {
        final loader =
            widget.cachedMissionLoader ??
            (String? id) => SyncService.instance.cachedMissionRow(
              requestId: id,
            );
        row = await loader(widget.requestId);
      } catch (_) {
        row = null;
      }
      if (!mounted) return;
      setState(() {
        if (row != null) {
          _mission = CurrentMission.fromRow(row);
          _fromCache = true;
          _updatedAt = DateTime.tryParse(
            '${row[LocalDatabase.caseCachedAtKey] ?? ''}',
          );
        } else {
          _loadError = 'Could not load your mission. Check your connection.';
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onStatusUpdated(MissionStatusUpdate update) {
    final mission = _mission;
    if (mission == null || mission.requestId != update.requestId) return;
    setState(() {
      _mission = mission.copyWith(
        status: update.step.requestStatus,
        updatedAt: update.timestamp,
      );
    });
  }

  String _residentStep(String status) {
    final reached = MissionStatusFlow.reachedStep(status);
    if (reached != null) return reached.residentStepLabel;
    return switch (status) {
      'pending' => 'Request received',
      'acknowledged' => 'Request acknowledged',
      'assigned' => 'Response team assigned',
      _ => 'Status unavailable',
    };
  }

  Widget _row(BuildContext context, IconData icon, String title, String value,
      {Key? valueKey}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: Text(title, style: Theme.of(context).textTheme.labelLarge),
          ),
          Expanded(child: Text(value, key: valueKey)),
        ],
      ),
    );
  }

  // RQF-389: quick ETA delay broadcast option.
  Future<void> _openEtaDelayDialog(
      BuildContext context,
      String requestId,
      ) async {
    final messenger = ScaffoldMessenger.of(context);
    final reasonController = TextEditingController();
    int delayMinutes = 30;

    final picked = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Broadcast ETA Delay'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Notify the resident of an updated ETA.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                Text(
                  'Delay: $delayMinutes minutes',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Slider(
                  value: delayMinutes.toDouble(),
                  min: 10,
                  max: 180,
                  divisions: 17,
                  label: '$delayMinutes min',
                  onChanged: (v) => setDialogState(
                        () => delayMinutes = v.round(),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [15, 30, 60, 120].map((m) {
                    return ChoiceChip(
                      label: Text('$m min'),
                      selected: delayMinutes == m,
                      onSelected: (_) =>
                          setDialogState(() => delayMinutes = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Reason (optional)',
                    hintText: 'e.g. heavy traffic, blocked bridge',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('current_mission_eta_delay_send'),
              onPressed: () => Navigator.pop(dialogContext, delayMinutes),
              child: const Text('Broadcast'),
            ),
          ],
        ),
      ),
    );

    if (picked == null) return;

    try {
      await _missionService.broadcastEtaDelay(
        requestId: requestId,
        delayMinutes: picked,
        reason: reasonController.text.trim(),
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text('ETA delay of $picked min broadcast.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not broadcast: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mission = _mission;

    final header = Row(
      children: [
        Expanded(child: Text('Current Mission', style: textTheme.titleMedium)),
        IconButton(
          key: const Key('current_mission_refresh'),
          tooltip: 'Refresh mission',
          icon: const Icon(Icons.refresh),
          onPressed: _loading ? null : _load,
        ),
      ],
    );

    Widget body;
    if (_loading && mission == null) {
      body = const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_loadError != null && mission == null) {
      body = Text(_loadError!, key: const Key('current_mission_error'));
    } else if (mission == null) {
      body = const Text(
        'No active mission assigned to you or your team.',
        key: Key('current_mission_empty'),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(context, Icons.tag, 'Case ID', mission.caseId,
              valueKey: const Key('current_mission_case_id')),
          _row(context, Icons.place_outlined, 'Address', mission.addressLabel,
              valueKey: const Key('current_mission_address')),
          _row(context, Icons.timer_outlined, 'ETA', mission.etaLabel,
              valueKey: const Key('current_mission_eta')),
          _row(context, Icons.visibility_outlined, 'Resident sees',
              _residentStep(mission.status),
              valueKey: const Key('current_mission_resident_step')),
          if (_fromCache)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'Offline: showing the saved copy of this mission.',
                key: const Key('current_mission_offline'),
                style: textTheme.bodySmall?.copyWith(color: Colors.deepOrange),
              ),
            ),
          // RQF-450: how old the ETA and the status are.
          LastUpdatedLabel(
            updatedAt: _updatedAt,
            isOffline: _fromCache,
            staleAfter: const Duration(minutes: 10),
            alwaysShow: true,
          ),
          const SizedBox(height: 12),
          // RQF-389: quick ETA delay broadcast
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('current_mission_eta_delay_button'),
              onPressed: _loading
                  ? null
                  : () => _openEtaDelayDialog(context, mission.requestId),
              icon: const Icon(Icons.schedule, size: 18),
              label: const Text('Broadcast ETA Delay'),
            ),
          ),
          const SizedBox(height: 12),
          MissionStatusButtons(
            broadcastService: widget.broadcastService,
            missionService: _missionService,
            requestId: mission.requestId,
            requestStatus: mission.status,
            onStatusUpdated: _onStatusUpdated,
          ),
        ],
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Padding(padding: const EdgeInsets.only(right: 8), child: body),
            // RQF-446: always shown, also when the mission cannot be loaded.
            Padding(
              padding: const EdgeInsets.only(top: 16, right: 8),
              child: _TacticalBroadcastBar(sender: widget.tacticalAlertSender),
            ),
          ],
        ),
      ),
    );
  }
}

/// RQF-446: large one-tap buttons for wet hands and heavy rain. One tap sends
/// the alert, there is no typing and no confirm step.
class _TacticalBroadcastBar extends StatefulWidget {
  const _TacticalBroadcastBar({this.sender});

  final TacticalAlertSender? sender;

  @override
  State<_TacticalBroadcastBar> createState() => _TacticalBroadcastBarState();
}

class _TacticalBroadcastBarState extends State<_TacticalBroadcastBar> {
  late final TacticalAlertSender _sender =
      widget.sender ?? TacticalAlertSender();

  /// The alert being sent. The buttons are off until it finishes, so rain
  /// drops on the screen cannot send it many times.
  TacticalAlertPreset? _sending;

  Future<void> _send(TacticalAlertPreset preset) async {
    if (_sending != null) return;
    setState(() => _sending = preset);
    HapticFeedback.heavyImpact();

    String message;
    var failed = false;
    try {
      final result = await _sender.send(preset);
      message = result.queued
          ? 'No signal. "${preset.label}" is saved and will be sent when you '
                'reconnect.'
          : '"${preset.label}" sent to your station.';
      if (!result.hasLocation) {
        message += ' GPS was not available. Give your location by radio.';
      }
    } catch (error) {
      failed = true;
      message = '"${preset.label}" was not sent. Use your radio. ($error)';
    }

    if (!mounted) return;
    setState(() => _sending = null);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: failed ? Colors.red : null,
        ),
      );
  }

  Widget _button(TacticalAlertPreset preset) {
    final color = switch (preset) {
      TacticalAlertPreset.needSecondBoat => Colors.blue.shade800,
      TacticalAlertPreset.roadCutOff => Colors.deepOrange.shade900,
      TacticalAlertPreset.medicalEscortNeeded => Colors.red.shade800,
      TacticalAlertPreset.lzClear => Colors.green.shade800,
    };

    return Expanded(
      child: FilledButton(
        key: Key('tactical_${preset.value}'),
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 80),
          padding: const EdgeInsets.all(8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: _sending == null ? () => _send(preset) : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(preset.icon, size: 28),
            const SizedBox(height: 4),
            Text(
              _sending == preset ? 'Sending...' : preset.label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buttonRow(TacticalAlertPreset left, TacticalAlertPreset right) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_button(left), const SizedBox(width: 12), _button(right)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      key: const Key('tactical_broadcast_bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tactical alerts', style: textTheme.titleSmall),
        Text(
          'One tap sends your GPS and team to your station.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _buttonRow(
          TacticalAlertPreset.needSecondBoat,
          TacticalAlertPreset.roadCutOff,
        ),
        const SizedBox(height: 12),
        _buttonRow(
          TacticalAlertPreset.medicalEscortNeeded,
          TacticalAlertPreset.lzClear,
        ),
        // A queued alert that the server refused after reconnect.
        ValueListenableBuilder<String?>(
          valueListenable: SyncService.instance.lastConflict,
          builder: (context, conflict, _) {
            if (conflict == null ||
                !conflict.startsWith(TacticalAlertSender.refusedPrefix)) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$conflict Use your radio.',
                key: const Key('tactical_refused'),
                style: textTheme.bodySmall?.copyWith(color: Colors.red),
              ),
            );
          },
        ),
      ],
    );
  }
}
