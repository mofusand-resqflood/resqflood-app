// ResQFlood | Shelter Manager | RQF-434: intake forecast card
import 'package:flutter/material.dart';

import '../../../../services/intake_forecast_service.dart';

class IntakeForecastCard extends StatefulWidget {
  const IntakeForecastCard({super.key, required this.shelterId, this.service});

  final String shelterId;
  final IntakeForecastService? service;

  @override
  State<IntakeForecastCard> createState() => _IntakeForecastCardState();
}

class _IntakeForecastCardState extends State<IntakeForecastCard> {
  late final IntakeForecastService _service =
      widget.service ?? IntakeForecastService();
  late Future<IntakeForecast> _forecast = _load();
  bool _redirecting = false;

  Future<IntakeForecast> _load() =>
      _service.fetchForecast(shelterId: widget.shelterId)..ignore();

  void _refresh() => setState(() {
    _forecast = _load();
  });

  Future<void> _redirect(OverflowSuggestion target) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _redirecting = true);
    try {
      await _service.redirectArrivals(toShelterId: target.id);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Arrivals redirected to ${target.name}. Command notified.',
          ),
        ),
      );
      if (mounted) _refresh();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _redirecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<IntakeForecast>(
          future: _forecast,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final forecast = snapshot.data;
            if (snapshot.hasError || forecast == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Unable to load intake forecast.'),
                  TextButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              );
            }
            return _content(context, forecast);
          },
        ),
      ),
    );
  }

  Widget _content(BuildContext context, IntakeForecast forecast) {
    final text = Theme.of(context).textTheme;
    final overflow = forecast.suggestedOverflow;
    final alreadyThere = overflow != null && forecast.redirectTo == overflow.id;
    final hours = forecast.hoursUntilFull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_graph),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Intake Forecast',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Chip(
              label: Text(forecast.source == 'ai' ? 'AI' : 'Trend rule'),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh forecast',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          hours == null
              ? 'Not filling up right now'
              : hours == 0
              ? 'Full now'
              : 'Estimated full in $hours hour(s)',
          key: const Key('forecast_hours'),
          style: text.titleSmall,
        ),
        Text(
          '${forecast.currentOccupancy}/${forecast.capacity} occupied · '
          '${forecast.arrivalsPerHour} arrivals per hour',
        ),
        if (forecast.summary.isNotEmpty)
          Text(forecast.summary, style: text.bodySmall),
        if (forecast.redirectTo != null) ...[
          const SizedBox(height: 8),
          Text(
            'Diversion active: arrivals go to '
            '${forecast.redirectName ?? 'another shelter'}.',
            key: const Key('forecast_diversion'),
            style: TextStyle(
              color: Colors.deepOrange.shade800,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (overflow == null)
          const Text('No other shelter has free places right now.')
        else ...[
          Text(
            'Suggested overflow: ${overflow.name} '
            '(${overflow.available} places free)',
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('forecast_redirect_button'),
            onPressed: _redirecting || alreadyThere
                ? null
                : () => _redirect(overflow),
            icon: Icon(alreadyThere ? Icons.check_circle : Icons.alt_route),
            label: Text(
              alreadyThere ? 'Diversion active' : 'Redirect Arrivals',
            ),
          ),
        ],
      ],
    );
  }
}
