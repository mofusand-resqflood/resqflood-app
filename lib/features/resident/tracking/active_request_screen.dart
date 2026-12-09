
import 'package:flutter/material.dart';

import '../../../models/sos_request.dart';
import '../../../services/case_update_service.dart';
import '../../../services/team_location_service.dart';
import '../../../services/tracking_service.dart';
import 'widgets/active_request_map.dart';
import 'widgets/i_am_safe_sheet.dart';
import 'widgets/quick_update_buttons.dart';
import 'widgets/request_progress_stepper.dart';
import 'widgets/safety_guidance_card.dart';
import 'widgets/share_location_button.dart';

class ActiveRequestScreen extends StatefulWidget {
  const ActiveRequestScreen({
    super.key,
    this.trackingService,
  });

  final TrackingService? trackingService;

  @override
  State<ActiveRequestScreen> createState() => _ActiveRequestScreenState();
}

class _ActiveRequestScreenState extends State<ActiveRequestScreen> {
  late final Stream<SosRequest?> _requestStream;

  String? _updatesRequestId;
  Stream<Map<String, DateTime>>? _updatesStream;

  String? _teamLocationRequestId;
  Stream<TeamLocationSnapshot?>? _teamLocationStream;

  @override
  void initState() {
    super.initState();
    _requestStream = (widget.trackingService ?? TrackingService.instance)
        .watchActiveRequest();
  }

  Stream<Map<String, DateTime>> _watchUpdates(String requestId) {
    if (_updatesRequestId != requestId || _updatesStream == null) {
      _updatesRequestId = requestId;
      _updatesStream = CaseUpdateService.instance.watchMilestoneTimes(
        requestId,
      );
    }

    return _updatesStream!;
  }

  Stream<TeamLocationSnapshot?> _watchTeamLocation(String requestId) {
    if (_teamLocationRequestId != requestId || _teamLocationStream == null) {
      _teamLocationRequestId = requestId;
      _teamLocationStream = TeamLocationService.instance
          .watchResponderLocation(requestId);
    }

    return _teamLocationStream!;
  }

  Future<void> _reportSafe(String requestId) async {
    final reportedSafe = await IAmSafeSheet.show(
      context,
      requestId: requestId,
    );

    if (!mounted || reportedSafe != true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Your safety update was sent to the response team. '
              'Your request remains active.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Active Request'),
      ),
      body: StreamBuilder<SosRequest?>(
        stream: _requestStream,
        builder: (context, snapshot) {
          final request = snapshot.data;

          if (snapshot.hasError && request == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Unable to check your request. '
                      'Retrying automatically...',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          if (request == null || !request.isActive) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'You do not have an active emergency request.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final lastUpdated = request.updatedAt ?? request.createdAt;

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Icon(
                Icons.emergency,
                size: 48,
                color: Colors.red,
              ),
              const SizedBox(height: 12),

              const Text(
                'Your request is being tracked',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),

              // Current request status and ETA.
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CURRENT STATUS',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 8),

                      Text(
                        request.statusLabel,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Divider(height: 28),

                      const Text(
                        'LAST-KNOWN ETA',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 8),

                      Text(
                        request.etaLabel,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Divider(height: 28),

                      Text(
                        'Last updated: ${lastUpdated.toLocal()}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),

                      if (request.isCached) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'This is the last saved information. '
                              'Live updates are temporarily unavailable.',
                          style: TextStyle(
                            color: Colors.deepOrange,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Live map showing resident and response team.
              const Text(
                'LIVE LOCATION',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),

              StreamBuilder<TeamLocationSnapshot?>(
                stream: _watchTeamLocation(request.id!),
                builder: (context, teamSnapshot) {
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: ActiveRequestMap(
                        residentLatitude: request.latitude,
                        residentLongitude: request.longitude,
                        responderLocation: teamSnapshot.data,
                        isResponderLoading:
                        teamSnapshot.connectionState ==
                            ConnectionState.waiting,
                        responderError: teamSnapshot.hasError,
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 20),

              // Four-stage rescue progress tracker.
              const Text(
                'RESCUE PROGRESS',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),

              StreamBuilder<Map<String, DateTime>>(
                stream: _watchUpdates(request.id!),
                builder: (context, updatesSnapshot) {
                  return RequestProgressStepper(
                    status: request.status,
                    milestoneTimes: updatesSnapshot.data ?? const {},
                  );
                },
              ),

              const SizedBox(height: 20),

              // Safety guidance for the resident.
              const SafetyGuidanceCard(),

              const SizedBox(height: 16),

              // Share request details and map location.
              ShareLocationButton(
                request: request,
              ),

              const SizedBox(height: 12),

              // Report that the resident is currently safe.
              // This inserts a case update only; it does not close
              // or cancel the rescue request.
              OutlinedButton.icon(
                onPressed: () => _reportSafe(request.id!),
                icon: const Icon(
                  Icons.health_and_safety_outlined,
                ),
                label: const Text('I Am Safe'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.green,
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Quick updates sent to the response team.
              QuickUpdateButtons(
                requestId: request.id!,
              ),

              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }
}
