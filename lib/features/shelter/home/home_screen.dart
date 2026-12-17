import 'package:flutter/material.dart';

import '../../../services/occupancy_service.dart';
import '../occupancy/widgets/capacity_status_card.dart';
import '../occupancy/widgets/hourly_arrivals_chart.dart';
import 'widgets/active_delivery_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onOpenLiveTracking,
  });

  final VoidCallback? onOpenLiveTracking;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final OccupancyService _service = OccupancyService();
  late Future<Map<String, dynamic>> _dashboard;

  @override
  void initState() {
    super.initState();
    _dashboard = _service.loadDashboard();
  }

  Future<void> _refresh() async {
    final request = _service.loadDashboard();
    setState(() => _dashboard = request);
    await request;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _dashboard,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ActiveDeliveryCard(
                onOpenLiveTracking: widget.onOpenLiveTracking ?? () {},
              ),
              const SizedBox(height: 20),
              const Icon(Icons.cloud_off, size: 40),
              const SizedBox(height: 12),
              Text(
                'Could not load shelter occupancy.',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text('${snapshot.error}', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Center(
                child: FilledButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ),
            ],
          );
        }

        final data = snapshot.data;
        if (data == null) return const SizedBox.shrink();

        final shelter =
            Map<String, dynamic>.from(data['shelter'] as Map);
        final arrivals =
            List<Map<String, dynamic>>.from(data['arrivals'] as List);

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            key: const PageStorageKey<String>('shelter_occupancy_dashboard'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              ActiveDeliveryCard(
                onOpenLiveTracking: widget.onOpenLiveTracking ?? () {},
              ),
              const SizedBox(height: 12),
              Text(
                shelter['name']?.toString() ?? 'Your shelter',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              if ((shelter['address'] ?? '').toString().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 12),
                  child: Text(
                    shelter['address'].toString(),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              CapacityStatusCard(
                capacity: data['capacity'] as int,
                occupied: data['people_count'] as int,
                households: data['household_count'] as int,
                shelterStatus: data['status'] as String,
              ),
              const SizedBox(height: 12),
              HourlyArrivalsChart(arrivals: arrivals),
              const SizedBox(height: 12),
              Text(
                'Current needs',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _NeedSummary(
                food: data['food_needed'] as int,
                water: data['water_needed'] as int,
                medical: data['medical_needed'] as int,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh dashboard'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NeedSummary extends StatelessWidget {
  const _NeedSummary({
    required this.food,
    required this.water,
    required this.medical,
  });

  final int food;
  final int water;
  final int medical;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(child: _NeedItem(label: 'Food', value: food)),
            Expanded(child: _NeedItem(label: 'Water', value: water)),
            Expanded(child: _NeedItem(label: 'Medical', value: medical)),
          ],
        ),
      ),
    );
  }
}

class _NeedItem extends StatelessWidget {
  const _NeedItem({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$value',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
