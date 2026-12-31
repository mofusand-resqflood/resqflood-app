// ResQFlood | Shelter Manager | RQF-434: AI intake forecast card
import 'package:flutter/material.dart';

import '../../../../services/intake_forecast_service.dart';

class IntakeForecastCard extends StatefulWidget {
  final String shelterId;
  final IntakeForecastService? service;

  const IntakeForecastCard({
    super.key,
    required this.shelterId,
    this.service,
  });

  @override
  State<IntakeForecastCard> createState() => _IntakeForecastCardState();
}

class _IntakeForecastCardState extends State<IntakeForecastCard> {
  late final IntakeForecastService _service;
  late Future<IntakeForecast> _forecastFuture;
  bool _redirecting = false;
  String? _activeRedirectId;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? IntakeForecastService();
    _forecastFuture = _service.fetchForecast(shelterId: widget.shelterId);
  }

  void _refresh() {
    setState(() {
      _forecastFuture = _service.fetchForecast(shelterId: widget.shelterId);
    });
  }

  Future<void> _handleRedirect(IntakeForecast forecast) async {
    final target = forecast.suggestedOverflow;
    if (target == null) return;

    setState(() => _redirecting = true);
    try {
      await _service.redirectArrivals(
        fromShelterId: forecast.shelterId,
        fromShelterName: forecast.shelterName,
        toShelterId: target.id,
        toShelterName: target.name,
      );
      if (!mounted) return;
      setState(() => _activeRedirectId = target.id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Arrivals redirected to ${target.name}. Command notified.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to redirect arrivals: $e')),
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
          future: _forecastFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              );
            }

            if (snapshot.hasError || !snapshot.hasData) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Unable to load intake forecast.'),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              );
            }

            final forecast = snapshot.data!;
            final overflow = forecast.suggestedOverflow;
            final redirectId = _activeRedirectId ?? forecast.redirectTo;
            final isRedirected = redirectId != null && redirectId.isNotEmpty;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_graph),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Intake Forecast',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Chip(
                      label: Text(
                        forecast.source == 'ai' ? 'AI' : 'Trend Rule',
                        style: const TextStyle(fontSize: 12),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: _refresh,
                      tooltip: 'Refresh forecast',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  forecast.hoursUntilFull != null
                      ? 'Estimated full in ${forecast.hoursUntilFull} hr(s)'
                      : 'Not filling up right now',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${forecast.currentOccupancy}/${forecast.capacity} occupied • '
                      '${forecast.arrivalsPerHour}/hr arrival rate',
                ),
                if (forecast.summary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    forecast.summary,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (overflow != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.alt_route),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Suggested overflow: ${overflow.name} (${overflow.available} beds open)',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: (_redirecting || isRedirected)
                          ? null
                          : () => _handleRedirect(forecast),
                      icon: _redirecting
                          ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                          : Icon(
                        isRedirected
                            ? Icons.check_circle
                            : Icons.directions,
                      ),
                      label: Text(
                        isRedirected
                            ? 'Diversion Active'
                            : 'Redirect Arrivals to ${overflow.name}',
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}