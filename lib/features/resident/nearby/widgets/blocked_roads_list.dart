import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/last_updated_label.dart';
import '../../../../models/blocked_road.dart';
import '../../../../services/blocked_road_service.dart';

class BlockedRoadsList extends StatefulWidget {
  const BlockedRoadsList({super.key, this.blockedRoadService});

  /// Tests pass a fake service. The app uses the real one.
  final BlockedRoadService? blockedRoadService;

  @override
  State<BlockedRoadsList> createState() => _BlockedRoadsListState();
}

class _BlockedRoadsListState extends State<BlockedRoadsList> {
  late final BlockedRoadService _service =
      widget.blockedRoadService ?? BlockedRoadService();

  /// RQF-450: when the live list last arrived.
  DateTime? _updatedAt;
  late final Stream<List<BlockedRoad>> _roads = _service.getVerifiedRoads().map(
    (roads) {
      _updatedAt = DateTime.now();
      return roads;
    },
  );

  String _verificationTimeLabel(DateTime? verifiedAt) {
    if (verifiedAt == null) {
      return 'Verification time unavailable';
    }

    final localTime = verifiedAt.toLocal();
    final formatted = DateFormat('dd/MM/yyyy HH:mm', 'en_US').format(localTime);

    return 'Verified: $formatted (local time)';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BlockedRoad>>(
      stream: _roads,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          // RQF-450: show the saved list with its time.
          return FutureBuilder<CachedRoads?>(
            future: BlockedRoadCache.read(),
            builder: (context, cacheSnapshot) {
              final saved = cacheSnapshot.data;
              if (saved != null) {
                return _buildList(
                  saved.roads,
                  updatedAt: saved.updatedAt,
                  isOffline: true,
                );
              }
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16.0),
                child: Text(
                  'Unable to load blocked roads. Please try again later.',
                  style: TextStyle(color: Colors.grey),
                ),
              );
            },
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        return _buildList(
          snapshot.data ?? [],
          updatedAt: _updatedAt,
          isOffline: false,
        );
      },
    );
  }

  Widget _buildList(
    List<BlockedRoad> roads, {
    required DateTime? updatedAt,
    required bool isOffline,
  }) {
    final freshness = LastUpdatedLabel(
      updatedAt: updatedAt,
      isOffline: isOffline,
    );

    if (roads.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16.0),
            child: Text(
              'No verified blocked roads available.',
              style: TextStyle(color: Colors.grey),
            ),
          ),
          freshness,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Blocked Roads',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        freshness,
        const SizedBox(height: 8),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: roads.length,
          itemBuilder: (context, index) {
            final road = roads[index];

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: Colors.red.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.red.shade200),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red,
                ),
                title: Text(
                  road.roadName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(road.note),
                    const SizedBox(height: 4),
                    Text(
                      _verificationTimeLabel(road.verifiedAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.red.shade700,
                        fontWeight: FontWeight.w600,
                      ),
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
