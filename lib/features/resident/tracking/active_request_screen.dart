import 'package:flutter/material.dart';

import '../../../core/app_routes.dart';
import '../../../core/last_updated_label.dart';
import '../../../models/sos_request.dart';
import '../../../services/case_update_service.dart';
import '../../../services/sos_service.dart';
import '../../../services/tracking_service.dart';
import 'widgets/eta_delay_banner.dart';
import 'widgets/i_am_safe_sheet.dart';
import 'widgets/live_eta_map.dart';
import 'widgets/quick_update_buttons.dart';
import 'widgets/request_progress_stepper.dart';
import 'widgets/safety_guidance_card.dart';
import 'widgets/share_location_button.dart';

class ActiveRequestScreen extends StatefulWidget {
  const ActiveRequestScreen({super.key, this.trackingService});

  final TrackingService? trackingService;

  @override
  State<ActiveRequestScreen> createState() => _ActiveRequestScreenState();
}

class _ActiveRequestScreenState extends State<ActiveRequestScreen> {
  late final TrackingService _trackingService;
  late final Stream<SosRequest?> _requestStream;
  bool _closingRequest = false;

  String? _updatesRequestId;
  Stream<Map<String, DateTime>>? _updatesStream;

  String? _etaRequestId;
  Stream<EtaDelayNotice?>? _etaStream;

  String? _teamLocationRequestId;
  Stream<TeamLocationUpdate>? _teamLocationStream;

  @override
  void initState() {
    super.initState();
    _trackingService = widget.trackingService ?? TrackingService.instance;
    _requestStream = _trackingService.watchActiveRequest();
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

  // RQF-389: the latest ETA delay a responder broadcast for this request.
  Stream<EtaDelayNotice?> _watchEtaDelay(String requestId) {
    if (_etaRequestId != requestId || _etaStream == null) {
      _etaRequestId = requestId;
      try {
        _etaStream = CaseUpdateService.instance.watchEtaDelay(requestId);
      } catch (_) {
        _etaStream = Stream<EtaDelayNotice?>.value(null);
      }
    }

    return _etaStream!;
  }

  // RQF-315: Team location for the live ETA map (Supabase Realtime).
  Stream<TeamLocationUpdate> _watchTeamLocation(String requestId) {
    if (_teamLocationRequestId != requestId || _teamLocationStream == null) {
      _teamLocationRequestId = requestId;
      _teamLocationStream = _trackingService.watchTeamLocation(requestId);
    }

    return _teamLocationStream!;
  }

  // RQF-317: I Am Safe sheet with two options.
  Future<void> _showSafeOptions(SosRequest request) async {
    if (_closingRequest) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => IAmSafeSheet(
        onSafeAtHome: () => _closeRequest(request, arrivedAtPps: false),
        onArrivedAtPps: () => _closeRequest(request, arrivedAtPps: true),
      ),
    );
  }

  Future<void> _closeRequest(
    SosRequest request, {
    required bool arrivedAtPps,
  }) async {
    if (_closingRequest) return;

    setState(() => _closingRequest = true);

    try {
      final requestId = request.id;

      if (requestId == null || requestId.isEmpty) {
        throw StateError('The request ID is unavailable.');
      }

      final passToken = await SosService.instance.closeActiveRequest(
        requestId: requestId,
        arrivedAtPps: arrivedAtPps,
      );

      if (!mounted) return;

      if (arrivedAtPps && passToken != null) {
        Navigator.pushNamed(
          context,
          AppRoutes.shelterQrPass,
          arguments: passToken,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your request has been cancelled. '
              'The response team has been released.',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to update your request: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _closingRequest = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Active Request')),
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
              return const Center(child: CircularProgressIndicator());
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
              const Icon(Icons.emergency, size: 48, color: Colors.red),
              const SizedBox(height: 12),

              const Text(
                'Your request is being tracked',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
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

                      // RQF-450: how old the status and the ETA are.
                      LastUpdatedLabel(
                        updatedAt: request.isCached
                            ? request.lastConfirmedAt ?? lastUpdated
                            : lastUpdated,
                        isOffline: request.isCached,
                        // Without an ETA nothing here goes out of date.
                        staleAfter: request.lastKnownEtaMinutes == null
                            ? null
                            : const Duration(minutes: 15),
                        alwaysShow: true,
                      ),

                      if (request.isCached) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'This is the last saved information. '
                          'Live updates are temporarily unavailable.',
                          style: TextStyle(color: Colors.deepOrange),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // RQF-315: Live ETA map showing resident, team and ETA.
              const Text(
                'LIVE ETA MAP',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),

              StreamBuilder<TeamLocationUpdate>(
                stream: _watchTeamLocation(request.id!),
                builder: (context, teamSnapshot) {
                  final teamUpdate = teamSnapshot.data;

                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: LiveEtaMap(
                        request: request,
                        teamLocation: teamUpdate?.location,
                        teamIsLive: teamUpdate?.isLive ?? true,
                        isTeamLoading: teamUpdate == null,
                      ),
                    ),
                  );
                },
              ),

              // RQF-389: ETA delay broadcast by the responder.
              StreamBuilder<EtaDelayNotice?>(
                stream: _watchEtaDelay(request.id!),
                builder: (context, etaSnapshot) {
                  final notice = etaSnapshot.data;
                  if (notice == null) return const SizedBox(height: 20);

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: EtaDelayBanner(notice: notice),
                  );
                },
              ),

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
              SafetyGuidanceCard(request: request),

              const SizedBox(height: 16),

              // Share request details and map location.
              ShareLocationButton(request: request),

              const SizedBox(height: 12),

              // RQF-317: close the request as Safe at Home or
              // Arrived at PPS (both ask for confirmation first).
              OutlinedButton.icon(
                onPressed: _closingRequest
                    ? null
                    : () => _showSafeOptions(request),
                icon: _closingRequest
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.health_and_safety_outlined),
                label: Text(
                  _closingRequest ? 'Updating request...' : 'I Am Safe',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.green,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),

              const SizedBox(height: 16),

              // Quick updates sent to the response team.
              QuickUpdateButtons(requestId: request.id!),

              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }
}
