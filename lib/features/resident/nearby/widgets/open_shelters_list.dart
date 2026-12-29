import 'package:flutter/material.dart';

import '../../../../core/last_updated_label.dart';
import '../../../../models/shelter.dart';
import '../../../../services/nearby_service.dart';

class OpenSheltersList extends StatefulWidget {
  const OpenSheltersList({super.key, this.nearbyService});

  /// Tests pass a fake service. The app uses the real one.
  final NearbyService? nearbyService;

  @override
  State<OpenSheltersList> createState() => _OpenSheltersListState();
}

class _OpenSheltersListState extends State<OpenSheltersList> {
  late final NearbyService _service = widget.nearbyService ?? NearbyService();

  /// RQF-450: when the live list last arrived.
  DateTime? _updatedAt;
  late final Stream<List<Shelter>> _shelters = _service.getOpenShelters().map((
    shelters,
  ) {
    _updatedAt = DateTime.now();
    return shelters;
  });

  Future<({List<Shelter> shelters, DateTime? updatedAt})> _loadSaved() async =>
      (
        shelters: await _service.getCachedShelters(),
        updatedAt: await _service.getCachedSheltersTime(),
      );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Shelter>>(
      stream: _shelters,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError || !snapshot.hasData) {
          // Offline Fallback
          return FutureBuilder(
            future: _loadSaved(),
            builder: (context, cacheSnapshot) {
              final saved = cacheSnapshot.data;
              if (saved != null && saved.shelters.isNotEmpty) {
                return _buildList(
                  context,
                  saved.shelters,
                  isOffline: true,
                  updatedAt: saved.updatedAt,
                );
              }
              return const Text('No shelters available offline.');
            },
          );
        }

        return _buildList(
          context,
          snapshot.data!,
          isOffline: false,
          updatedAt: _updatedAt,
        );
      },
    );
  }

  Widget _buildList(
    BuildContext context,
    List<Shelter> shelters, {
    required bool isOffline,
    required DateTime? updatedAt,
  }) {
    if (shelters.isEmpty) return const Text('No open shelters found nearby.');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Open Shelters',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (isOffline) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'Offline',
                  style: TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
            ],
          ],
        ),
        // RQF-450: capacities change fast, so show how old they are.
        LastUpdatedLabel(updatedAt: updatedAt, isOffline: isOffline),
        const SizedBox(height: 8),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: shelters.length,
          itemBuilder: (context, index) {
            final shelter = shelters[index];
            final capacityRatio = shelter.capacity > 0
                ? (shelter.currentOccupancy / shelter.capacity)
                : 0.0;

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            shelter.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // RQF-431: Open, Nearly Full or Full.
                        Text(
                          shelter.statusLabel,
                          key: Key('shelter_status_${shelter.id}'),
                          style: TextStyle(
                            color: shelter.statusColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      shelter.address,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),

                    const SizedBox(height: 8),

                    if (shelter.distance != null)
                      Row(
                        children: [
                          const Icon(
                            Icons.directions_car,
                            size: 14,
                            color: Colors.blue,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${(shelter.distance! / 1000).toStringAsFixed(1)} km away',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue,
                            ),
                          ),
                        ],
                      ),

                    const SizedBox(height: 12),

                    // Capacity Bar
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${shelter.freePlaces} free places',
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        Text(
                          '${shelter.currentOccupancy}/${shelter.capacity}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: capacityRatio,
                      backgroundColor: Colors.grey.shade300,
                      color: capacityRatio >= 1
                          ? Colors.red
                          : capacityRatio >= 0.85
                          ? Colors.orange
                          : Colors.green,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
