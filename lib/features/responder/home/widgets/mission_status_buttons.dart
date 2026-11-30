// ResQFlood | First Responder | Home: En Route to Completed buttons
import 'package:flutter/material.dart';

import '../../../../services/location_broadcast_service.dart';

class MissionStatusButtons extends StatelessWidget {
  const MissionStatusButtons({
    super.key,
    required this.broadcastService,
    this.requestId,
  });

  final LocationBroadcastService broadcastService;
  final String? requestId;

  static const List<ResponderMissionStatus> _missionSteps = [
    ResponderMissionStatus.enRoute,
    ResponderMissionStatus.onScene,
    ResponderMissionStatus.transporting,
    ResponderMissionStatus.completed,
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: broadcastService,
      builder: (context, _) {
        final currentStatus = broadcastService.status;
        final isBroadcasting = broadcastService.isBroadcasting;
        final lastBroadcast = broadcastService.lastBroadcast;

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
                      color: isBroadcasting
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isBroadcasting
                            ? 'Live Team GPS Active (every 30s)'
                            : !broadcastService.isOnDuty
                            ? 'GPS Broadcast Paused (Off Duty)'
                            : currentStatus ==
                            ResponderMissionStatus.completed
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
                  children: _missionSteps.map((step) {
                    final isSelected = currentStatus == step;
                    return ChoiceChip(
                      label: Text(step.label),
                      selected: isSelected,
                      onSelected: broadcastService.isOnDuty
                          ? (_) {
                        broadcastService.onMissionStatusUpdated(
                          step,
                          requestId: requestId,
                        );
                      }
                          : null,
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}