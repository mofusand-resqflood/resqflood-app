// ResQFlood | Shelter Manager | Home: Active convoy
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../models/convoy.dart';
import '../../../../services/convoy_service.dart';
import '../../deliver/deliver_screen.dart';

/// Home card that shows the active field delivery (convoy): status,
/// volunteer drivers, ETA and a 5-step progress bar, with a link to
/// Live Tracking and POD in the Deliver tab.
class ActiveDeliveryCard extends StatefulWidget {
  const ActiveDeliveryCard({
    super.key,
    this.convoyStream,
    this.onOpenLiveTracking,
  });

  /// Source of the active convoy. Defaults to
  /// [ConvoyService.watchActiveConvoy]. Tests pass sample data here.
  final Stream<Convoy?>? convoyStream;

  /// Opens Live Tracking and POD in the Deliver tab. When null, the card
  /// opens the Deliver screen as a new page instead.
  final VoidCallback? onOpenLiveTracking;

  @override
  State<ActiveDeliveryCard> createState() => _ActiveDeliveryCardState();
}

class _ActiveDeliveryCardState extends State<ActiveDeliveryCard> {
  late Stream<Convoy?> _stream;

  @override
  void initState() {
    super.initState();
    _stream = widget.convoyStream ?? _defaultStream();
  }

  Stream<Convoy?> _defaultStream() {
    try {
      return ConvoyService().watchActiveConvoy();
    } catch (error) {
      // For example Supabase not initialised: show the error message
      // instead of crashing the Home tab.
      return Stream<Convoy?>.error(error);
    }
  }

  @override
  void didUpdateWidget(covariant ActiveDeliveryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.convoyStream != oldWidget.convoyStream &&
        widget.convoyStream != null) {
      _stream = widget.convoyStream!;
    }
  }

  void _openDeliver() {
    final open = widget.onOpenLiveTracking;
    if (open != null) {
      open();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Deliver')),
          body: const DeliverScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('active_delivery_card'),
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: StreamBuilder<Convoy?>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const _CardMessage(
                key: Key('active_delivery_error'),
                icon: Icons.cloud_off,
                text:
                    'Could not load the active delivery. '
                    'Check your connection.',
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const SizedBox(
                height: 64,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final convoy = snapshot.data;
            if (convoy == null || !convoy.isActive) {
              return const _CardMessage(
                key: Key('active_delivery_empty'),
                icon: Icons.local_shipping_outlined,
                text: 'No active delivery right now.',
              );
            }
            return _ConvoyDetails(convoy: convoy, onOpen: _openDeliver);
          },
        ),
      ),
    );
  }
}

class _CardMessage extends StatelessWidget {
  const _CardMessage({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: colors.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: TextStyle(color: colors.onSurfaceVariant)),
        ),
      ],
    );
  }
}

class _ConvoyDetails extends StatelessWidget {
  const _ConvoyDetails({required this.convoy, required this.onOpen});

  final Convoy convoy;
  final VoidCallback onOpen;

  String _etaText() {
    final eta = convoy.etaAt;
    if (eta == null) return 'ETA not set';
    final time = DateFormat('h:mm a').format(eta);
    final minutes = eta.difference(DateTime.now()).inMinutes;
    if (minutes <= 0) return 'ETA $time (due now)';
    if (minutes < 60) return 'ETA $time (in $minutes min)';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return 'ETA $time (in ${hours}h ${rest}m)';
  }

  /// RQF-422: latest reached step and the time it was reached.
  String _stepText(int step, List<String> labels) {
    if (step <= 0) {
      return 'Not started yet. Next: ${labels.first}';
    }
    final text = 'Step $step of ${Convoy.totalSteps}: ${labels[step - 1]}';
    final at = convoy.lastStepAt;
    if (at == null) return text;
    return '$text at ${DateFormat('h:mm a').format(at)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final drivers = convoy.driverNames;
    final step = convoy.currentStep;
    final labels = convoy.stepLabels;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.local_shipping, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Active field delivery',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Chip(
              key: const Key('active_delivery_status'),
              label: Text(convoy.statusLabel),
              backgroundColor: convoy.status == 'en_route'
                  ? colors.primaryContainer
                  : colors.secondaryContainer,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${convoy.code} · ${convoy.vehicleCount} '
          '${convoy.vehicleCount == 1 ? 'vehicle' : 'vehicles'}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.people_alt_outlined, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                drivers.isEmpty
                    ? 'Volunteer drivers: not assigned'
                    : 'Volunteer drivers: ${drivers.join(', ')}',
                key: const Key('active_delivery_drivers'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.schedule, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_etaText(), key: const Key('active_delivery_eta')),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _StepProgressBar(currentStep: step),
        const SizedBox(height: 8),
        Text(
          _stepText(step, labels),
          key: const Key('active_delivery_step_text'),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const Key('active_delivery_open_deliver'),
            onPressed: onOpen,
            icon: const Icon(Icons.map_outlined),
            label: const Text('Live Tracking & POD'),
          ),
        ),
      ],
    );
  }
}

/// Five segments with the numbers 1 to 5. Segments up to the current step
/// are filled.
class _StepProgressBar extends StatelessWidget {
  const _StepProgressBar({required this.currentStep});

  final int currentStep;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Delivery progress, step $currentStep of ${Convoy.totalSteps}',
      child: Row(
        children: List.generate(Convoy.totalSteps, (i) {
          final number = i + 1;
          final reached = number <= currentStep;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: number == Convoy.totalSteps ? 0 : 4,
              ),
              child: Column(
                children: [
                  Container(
                    key: Key('active_delivery_step_$number'),
                    height: 6,
                    decoration: BoxDecoration(
                      color: reached
                          ? colors.primary
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$number',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: number == currentStep
                          ? FontWeight.bold
                          : null,
                      color: reached ? colors.primary : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
