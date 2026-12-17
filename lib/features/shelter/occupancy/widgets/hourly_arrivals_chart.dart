// ResQFlood | Shelter Manager | Actual arrivals in the last 24 hours
import 'package:flutter/material.dart';

class HourlyArrivalsChart extends StatelessWidget {
  const HourlyArrivalsChart({
    super.key,
    required this.arrivals,
  });

  final List<Map<String, dynamic>> arrivals;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final firstHour = DateTime(now.year, now.month, now.day, now.hour)
        .subtract(const Duration(hours: 23));
    final hourly = List<int>.filled(24, 0);

    for (final arrival in arrivals) {
      final rawTime = arrival['arrived_at'];
      if (rawTime is! String) continue;

      final time = DateTime.tryParse(rawTime)?.toLocal();
      if (time == null) continue;

      final index = time.difference(firstHour).inHours;
      if (index >= 0 && index < 24) {
        hourly[index] +=
            (arrival['people_count'] as num?)?.toInt() ?? 0;
      }
    }

    final maximum = hourly.fold<int>(
      0,
      (current, value) => value > current ? value : current,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Arrivals — last 24 hours',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'People recorded in arrival logs, grouped by hour.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            if (arrivals.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text('No arrival records in the last 24 hours.'),
                ),
              )
            else
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(24, (index) {
                    final value = hourly[index];
                    final fraction =
                        maximum == 0 ? 0.0 : value / maximum;

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Tooltip(
                          message:
                              '${firstHour.add(Duration(hours: index)).hour}:00 — $value people',
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (value > 0)
                                Text(
                                  '$value',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall,
                                ),
                              const SizedBox(height: 3),
                              Container(
                                height: 100 * fraction + 2,
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            const SizedBox(height: 8),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('24h ago'),
                Text('12h ago'),
                Text('Now'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
