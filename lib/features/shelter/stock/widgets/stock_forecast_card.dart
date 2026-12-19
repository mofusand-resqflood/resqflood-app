// ResQFlood | Shelter Manager | Stock: AI Forecast Card (RQF-419)
import 'package:flutter/material.dart';

import '../../../../services/stock_forecast_service.dart';
import 'emergency_restock_sheet.dart';

class StockForecastCard extends StatelessWidget {
  const StockForecastCard({
    super.key,
    this.shelterId,
    this.service,
    this.onDispatched,
  });

  final String? shelterId;
  final StockForecastService? service;
  final VoidCallback? onDispatched;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final svc = service ?? StockForecastService.instance;

    return FutureBuilder<List<StockForecast>>(
      future: svc.fetchForecast(shelterId: shelterId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: Colors.orange),
                      const SizedBox(width: 8),
                      Text(
                        'AI Stock Forecast',
                        style: textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Forecast unavailable: ${snapshot.error}',
                    style: textTheme.bodySmall?.copyWith(color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }

        final items = snapshot.data ?? const <StockForecast>[];

        if (items.isEmpty) {
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No stock items predicted to run out in under 12 hours.',
                      style: textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome, color: Colors.deepOrange),
                    const SizedBox(width: 8),
                    Text(
                      'AI Stock Forecast',
                      style: textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        '${items.length} critical (<12h)',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Predicted to run out in under 12 hours based on stock movement burn rate.',
                  style: textTheme.bodySmall?.copyWith(color: Colors.grey),
                ),
                const SizedBox(height: 12),
                ...items.map((f) => _ForecastRow(
                  forecast: f,
                  service: svc,
                  onDispatched: onDispatched,
                )),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ForecastRow extends StatelessWidget {
  const _ForecastRow({
    required this.forecast,
    required this.service,
    this.onDispatched,
  });

  final StockForecast forecast;
  final StockForecastService service;
  final VoidCallback? onDispatched;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hours = forecast.hoursLeft ?? 999;

    Color urgencyColor = Colors.red.shade700;
    if (hours >= 8) urgencyColor = Colors.orange.shade800;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  forecast.name,
                  style: textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: urgencyColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: urgencyColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  '${hours.toStringAsFixed(1)}h left',
                  style: TextStyle(
                    color: urgencyColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'In stock: ${forecast.quantity.toStringAsFixed(0)} ${forecast.unit} · '
                'Burn rate: ${forecast.burnRatePerHour.toStringAsFixed(2)} ${forecast.unit}/hour',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: () async {
                final dispatched =
                await EmergencyRestockSheet.show(
                  context,
                  forecast: forecast,
                  service: service,
                );
                if (dispatched == true) {
                  onDispatched?.call();
                }
              },
              icon: const Icon(Icons.local_shipping_outlined, size: 18),
              label: const Text('Dispatch Emergency Restock'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}