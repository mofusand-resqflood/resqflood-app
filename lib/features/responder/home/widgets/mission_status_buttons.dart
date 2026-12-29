// ResQFlood | First Responder | Home: En Route to Completed buttons
//
// RQF-362: the buttons only work in order
// (En Route -> On Scene -> Transporting to PPS -> Completed),
// Completed asks for confirmation, and each saved step shows its time.
// RQF-363: every saved step is also sent to the team GPS broadcast.
// RQF-385: with no signal, the step is saved in the offline queue and sent
// in order when the signal returns.
// RQF-447: Completed asks for the PPS drop-off and an optional household scan.
import 'package:flutter/material.dart';

import '../../../../services/location_broadcast_service.dart';
import '../../../../services/mission_service.dart';
import '../../../../services/offline_queue_service.dart';
import '../../maps/widgets/nearby_shelters_sheet.dart'
    show ChosenPps, PpsDropoffAnswer, PpsDropoffDialog, ShelterLoader;

class MissionStatusButtons extends StatefulWidget {
  const MissionStatusButtons({
    super.key,
    required this.broadcastService,
    this.requestId,
    this.missionService,
    this.requestStatus,
    this.onStatusUpdated,
    this.queueOffline,
    this.loadShelters,
  });

  final LocationBroadcastService broadcastService;
  final String? requestId;

  /// When set, every step is saved to Supabase (requests + case_updates)
  /// before the GPS broadcast. When null, only the GPS broadcast is updated
  /// (RQF-363 behaviour).
  final MissionService? missionService;

  /// Current `requests.status` of the mission, for example 'assigned'.
  final String? requestStatus;

  final ValueChanged<MissionStatusUpdate>? onStatusUpdated;

  /// RQF-385: saves a step for later. Defaults to the shared offline queue.
  final Future<void> Function(String requestId, MissionStep step)?
  queueOffline;

  /// RQF-447: tests pass fake shelters. The app leaves it empty.
  final ShelterLoader? loadShelters;

  @override
  State<MissionStatusButtons> createState() => _MissionStatusButtonsState();
}

class _MissionStatusButtonsState extends State<MissionStatusButtons> {
  String? _status;
  bool _saving = false;
  String? _error;
  String? _warning;
  final Map<MissionStep, DateTime> _times = {};

  @override
  void initState() {
    super.initState();
    _status = widget.requestStatus ?? _statusFromBroadcast();
  }

  @override
  void didUpdateWidget(covariant MissionStatusButtons oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.requestId != oldWidget.requestId) {
      _times.clear();
      _error = null;
      _warning = null;
    }
    if (widget.requestStatus != oldWidget.requestStatus ||
        widget.requestId != oldWidget.requestId) {
      _status = widget.requestStatus ?? _statusFromBroadcast();
    }
  }

  /// Used when no request status is given (GPS-only mode).
  String _statusFromBroadcast() {
    return switch (widget.broadcastService.status) {
      ResponderMissionStatus.enRoute => MissionStep.enRoute.requestStatus,
      ResponderMissionStatus.onScene => MissionStep.onScene.requestStatus,
      ResponderMissionStatus.transporting =>
        MissionStep.transporting.requestStatus,
      ResponderMissionStatus.completed => MissionStep.completed.requestStatus,
      _ => 'assigned',
    };
  }

  /// RQF-447: asks for the PPS drop-off before Completed. Null = cancelled.
  Future<PpsDropoffAnswer?> _confirmCompleted() {
    return showDialog<PpsDropoffAnswer>(
      context: context,
      builder: (_) => PpsDropoffDialog(loadShelters: widget.loadShelters),
    );
  }

  /// RQF-385: a request that gets no answer in this time is treated as
  /// "no signal" and the step is queued. If the server did get it, the
  /// queued copy is dropped later by the forward-only rule.
  static const Duration saveTimeout = Duration(seconds: 20);

  /// RQF-385: true when earlier steps of this mission are still waiting in
  /// the offline queue. New steps must then wait behind them (keeps order).
  Future<bool> _hasQueuedSteps(String requestId) async {
    try {
      final latest = await OfflineQueueService.instance
          .latestQueuedMissionStatus(requestId);
      return latest != null;
    } catch (_) {
      return false;
    }
  }

  /// RQF-385: returns true when the step was saved in the offline queue.
  Future<bool> _queueStep(
    String requestId,
    MissionStep step, {
    String? note,
  }) async {
    try {
      final queue = widget.queueOffline;
      if (queue != null) {
        await queue(requestId, step);
      } else {
        await OfflineQueueService.instance.queueMissionStatus(
          requestId: requestId,
          toStatus: step.requestStatus,
          note: note,
        );
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _onStepPressed(MissionStep step) async {
    if (_saving || !MissionStatusFlow.canMoveTo(_status, step)) return;

    PpsDropoff? dropoff;
    if (step.needsConfirmation) {
      final answer = await _confirmCompleted();
      if (answer == null) return;
      dropoff = answer.dropoff;
    }
    if (!mounted) return;

    setState(() {
      _saving = true;
      _error = null;
      _warning = null;
    });

    try {
      final service = widget.missionService;
      final requestId = widget.requestId ?? '';
      final previousStatus = _status ?? '';
      MissionStatusUpdate? update;
      var queued = false;

      if (service != null &&
          requestId.isNotEmpty &&
          await _hasQueuedSteps(requestId)) {
        // RQF-385: earlier steps are not sent yet, so this one waits too.
        queued = await _queueStep(requestId, step, note: dropoff?.offlineNote);
        if (!queued) throw StateError('Offline queue failed.');
      } else if (service != null) {
        try {
          update = await service
              .updateStatus(
                requestId: requestId,
                step: step,
                // RQF-377: the PPS chosen in Nearby Shelters goes into the
                // case history with the "Transporting to PPS" step.
                note: step == MissionStep.transporting ? ChosenPps.note : null,
                dropoff: dropoff,
              )
              .timeout(saveTimeout);
        } on MissionStatusOrderException {
          rethrow;
        } on PpsDropoffException {
          rethrow;
        } catch (_) {
          // RQF-385: no signal or weak signal, the request did not get
          // through. Save the step on the phone instead.
          if (requestId.isEmpty ||
              !await _queueStep(requestId, step, note: dropoff?.offlineNote)) {
            rethrow;
          }
          queued = true;
        }
      }

      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _status = step.requestStatus;
        _times[step] = (update?.timestamp ?? now).toLocal();
        if (queued) {
          _warning =
              'No signal. "${step.label}" is saved on this phone and will '
              'be sent when the signal returns.'
              '${dropoff == null ? '' : ' The PPS may not know about this '
                        'drop-off. Ask the Shelter Manager to check the '
                        'family in.'}';
        } else if (update != null && !update.historySaved) {
          _warning =
              'Status saved, but the case history entry failed. '
              'Tell your dispatcher.';
        }
      });

      if (step == MissionStep.completed) ChosenPps.clear();

      final savedDropoff = update?.dropoff;
      if (savedDropoff != null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(savedDropoff.message),
            duration: const Duration(seconds: 8),
          ),
        );
      }

      if (update != null) {
        widget.onStatusUpdated?.call(update);
      } else if (queued) {
        widget.onStatusUpdated?.call(
          MissionStatusUpdate(
            requestId: requestId,
            step: step,
            previousStatus: previousStatus,
            timestamp: now.toUtc(),
            historySaved: false,
          ),
        );
      }

      // GPS broadcast problems must not undo a saved mission status.
      try {
        await widget.broadcastService.onMissionStatusUpdated(
          step.broadcastStatus,
          requestId: widget.requestId,
        );
      } catch (_) {}
    } on MissionStatusOrderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on PpsDropoffException catch (error) {
      if (mounted) {
        setState(
          () => _error = '${error.message}. The mission is not completed yet.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not save the status. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _time(DateTime time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _stepButton(BuildContext context, MissionStep step) {
    final reached = MissionStatusFlow.reachedStep(_status);
    final isDone = reached != null && step.index <= reached.index;
    final isNext = MissionStatusFlow.nextStep(_status) == step;
    final canTap =
        isNext &&
        !_saving &&
        widget.broadcastService.isOnDuty &&
        (widget.missionService == null || widget.requestId != null);
    final time = _times[step];

    final label = Text(
      isDone && time != null ? '${step.label} · ${_time(time)}' : step.label,
    );
    final key = Key('mission_step_${step.name}');

    if (isDone) {
      return OutlinedButton.icon(
        key: key,
        onPressed: null,
        icon: const Icon(Icons.check_circle),
        label: label,
      );
    }

    if (isNext) {
      return FilledButton.icon(
        key: key,
        onPressed: canTap ? () => _onStepPressed(step) : null,
        icon: _saving
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                step == MissionStep.completed
                    ? Icons.flag
                    : Icons.arrow_forward,
              ),
        label: label,
      );
    }

    return OutlinedButton.icon(
      key: key,
      onPressed: null,
      icon: const Icon(Icons.lock_outline),
      label: label,
    );
  }

  @override
  Widget build(BuildContext context) {
    final broadcastService = widget.broadcastService;

    return ListenableBuilder(
      listenable: broadcastService,
      builder: (context, _) {
        final currentStatus = broadcastService.status;
        final isBroadcasting = broadcastService.isBroadcasting;
        final lastBroadcast = broadcastService.lastBroadcast;
        final colors = Theme.of(context).colorScheme;

        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      isBroadcasting ? Icons.gps_fixed : Icons.gps_off,
                      size: 18,
                      color: isBroadcasting ? colors.primary : colors.outline,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isBroadcasting
                            ? 'Live Team GPS Active (every 30s)'
                            : !broadcastService.isOnDuty
                            ? 'GPS Broadcast Paused (Off Duty)'
                            : currentStatus == ResponderMissionStatus.completed
                            ? 'Mission Completed — GPS Broadcast Stopped'
                            : 'Select a mission status to broadcast GPS',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
                if (lastBroadcast != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Last sent (${lastBroadcast.missionStatus.label}): '
                    '${lastBroadcast.latitude.toStringAsFixed(5)}, '
                    '${lastBroadcast.longitude.toStringAsFixed(5)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final step in MissionStep.values)
                      _stepButton(context, step),
                  ],
                ),
                const SizedBox(height: 8),
                if (_error != null)
                  Text(
                    _error!,
                    key: const Key('mission_status_error'),
                    style: TextStyle(color: colors.error),
                  ),
                if (_warning != null)
                  Text(
                    _warning!,
                    key: const Key('mission_status_warning'),
                    style: const TextStyle(color: Colors.deepOrange),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}