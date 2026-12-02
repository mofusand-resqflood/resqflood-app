import 'package:flutter/material.dart';

import '../../../models/live_eta.dart';
import '../../../services/tracking_service.dart';
import 'widgets/live_eta_map.dart';

class ActiveRequestScreen extends StatefulWidget {
  const ActiveRequestScreen({
    super.key,
    this.trackingStream,
    this.showMapTiles = true,
  });

  final Stream<LiveEtaState>? trackingStream;
  final bool showMapTiles;

  @override
  State<ActiveRequestScreen> createState() => _ActiveRequestScreenState();
}

class _ActiveRequestScreenState extends State<ActiveRequestScreen> {
  late Stream<LiveEtaState> _stream;

  @override
  void initState() {
    super.initState();
    _stream = widget.trackingStream ?? TrackingService.instance.watchLiveEta();
  }

  @override
  void didUpdateWidget(covariant ActiveRequestScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.trackingStream != widget.trackingStream) {
      _stream =
          widget.trackingStream ?? TrackingService.instance.watchLiveEta();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Active Request')),
    body: StreamBuilder<LiveEtaState>(
      stream: _stream,
      builder: (context, snapshot) {
        final data = snapshot.data;

        if (data == null || data.loading) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Unable to check your request. Please retry.'),
              ),
            );
          }

          return const Center(child: CircularProgressIndicator());
        }

        final request = data.request;

        if (request == null || !request.isActive) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                data.error ?? 'You do not have an active emergency request.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Icon(Icons.emergency, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            const Text(
              'Your request is being tracked',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('CURRENT STATUS'),
                    const SizedBox(height: 8),
                    Text(
                      request.statusLabel,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Request updated: '
                      '${(request.updatedAt ?? request.createdAt).toLocal()}',
                    ),
                    if (data.error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        data.error!,
                        style: const TextStyle(color: Colors.deepOrange),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            LiveEtaMap(
              key: ValueKey('${request.residentId}:${request.id}'),
              tracking: data,
              showTiles: widget.showMapTiles,
            ),
            const SizedBox(height: 16),
            const Text(
              'The blue marker is the location sent with your SOS, '
              'not continuous phone tracking. Keep your phone '
              'available for the response team.',
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    ),
  );
}
