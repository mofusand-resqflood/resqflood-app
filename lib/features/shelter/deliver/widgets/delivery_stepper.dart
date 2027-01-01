// ResQFlood | Shelter Manager | Deliver: 5-step stepper
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../models/convoy.dart';
import '../../../../services/convoy_service.dart';

/// Saves one step and returns the saved row (with its server time).
typedef DeliveryStepUpdater = Future<ConvoyStep> Function(
  String convoyId,
  int stepOrder,
);

/// RQF-422: the shelter manager updates delivery progress with 5 steps.
///
/// - All 5 steps can be tapped. Only the next step is saved; tapping a
///   done step or a later step shows why it is blocked (forward only).
/// - Each saved step shows the time it was reached.
/// - Changes are saved with [ConvoyService.updateStep], which also updates
///   the convoy row, so the Home card refreshes in real time.
///
/// Step names come from [kDeliveryStepNames] in `models/convoy.dart`.
class DeliveryStepper extends StatefulWidget {
  const DeliveryStepper({super.key, this.convoyStream, this.onUpdateStep});

  /// Source of the active convoy. Defaults to
  /// [ConvoyService.watchActiveConvoy]. Tests pass sample data here.
  final Stream<Convoy?>? convoyStream;

  /// Saves a step. Defaults to [ConvoyService.updateStep].
  final DeliveryStepUpdater? onUpdateStep;

  @override
  State<DeliveryStepper> createState() => _DeliveryStepperState();
}

class _DeliveryStepperState extends State<DeliveryStepper> {
  late Stream<Convoy?> _stream;

  /// Steps saved on this device but not yet seen in the stream.
  final Map<int, ConvoyStep> _localSteps = {};
  String? _localConvoyId;

  /// Last convoy finished on this device. Kept on screen after Delivered,
  /// because a delivered convoy is no longer "active" in the stream.
  Convoy? _finished;

  int? _savingStep;

  @override
  void initState() {
    super.initState();
    _stream = widget.convoyStream ?? _defaultStream();
  }

  @override
  void didUpdateWidget(covariant DeliveryStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.convoyStream != oldWidget.convoyStream &&
        widget.convoyStream != null) {
      _stream = widget.convoyStream!;
    }
  }

  Stream<Convoy?> _defaultStream() {
    try {
      return ConvoyService().watchActiveConvoy();
    } catch (error) {
      // For example Supabase not initialised: show a message, not a crash.
      return Stream<Convoy?>.error(error);
    }
  }

  Future<ConvoyStep> _save(String convoyId, int stepOrder) {
    final update = widget.onUpdateStep;
    if (update != null) return update(convoyId, stepOrder);
    return ConvoyService().updateStep(convoyId: convoyId, stepOrder: stepOrder);
  }

  /// Stream data plus steps saved here that the stream has not sent yet.
  Convoy _merge(Convoy convoy) {
    if (_localConvoyId != convoy.id || _localSteps.isEmpty) return convoy;
    final byOrder = {for (final s in convoy.steps) s.stepOrder: s};
    _localSteps.forEach((order, local) {
      final remote = byOrder[order];
      if (remote == null || !remote.isDone) byOrder[order] = local;
    });
    return convoy.copyWith(steps: byOrder.values.toList());
  }

  void _showMessage(String text) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _onTapStep(Convoy convoy, int stepOrder) async {
    if (_savingStep != null) return;

    final blocked = ConvoyService.checkStepChange(
      reached: convoy.currentStep,
      requested: stepOrder,
    );
    if (blocked != null) {
      _showMessage(blocked);
      return;
    }

    final name = kDeliveryStepNames[stepOrder - 1];
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('delivery_step_confirm'),
        title: Text('Mark "$name" as done?'),
        content: const Text(
          'The time is saved now. Steps only move forward, '
          'so this cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('delivery_step_confirm_yes'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _savingStep = stepOrder);
    try {
      final saved = await _save(convoy.id, stepOrder);
      if (!mounted) return;
      final step = ConvoyStep(
        stepOrder: stepOrder,
        label: name,
        status: 'arrived',
        updatedAt: saved.updatedAt ?? DateTime.now(),
      );
      setState(() {
        if (_localConvoyId != convoy.id) {
          _localSteps.clear();
          _localConvoyId = convoy.id;
        }
        _localSteps[stepOrder] = step;
        if (stepOrder == Convoy.totalSteps) {
          _finished = _merge(convoy).copyWith(status: 'arrived');
        }
      });
      _showMessage('$name saved at ${_formatTime(step.updatedAt!)}.');
    } on ConvoyStepException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('Could not save the step. Please try again.');
    } finally {
      if (mounted) setState(() => _savingStep = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('delivery_stepper'),
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: StreamBuilder<Convoy?>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const _StepperMessage(
                key: Key('delivery_stepper_error'),
                icon: Icons.cloud_off,
                text: 'Could not load the delivery. Check your connection.',
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const SizedBox(
                height: 64,
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final live = snapshot.data;
            Convoy? convoy;
            if (live != null && live.isActive) {
              convoy = _merge(live);
            } else if (_finished != null) {
              convoy = _finished;
            }
            if (convoy == null) {
              return const _StepperMessage(
                key: Key('delivery_stepper_empty'),
                icon: Icons.local_shipping_outlined,
                text: 'No active delivery to update.',
              );
            }
            return _StepList(
              convoy: convoy,
              savingStep: _savingStep,
              onTapStep: (order) => _onTapStep(convoy!, order),
            );
          },
        ),
      ),
    );
  }
}

String _formatTime(DateTime time) => DateFormat('h:mm a').format(time);

class _StepperMessage extends StatelessWidget {
  const _StepperMessage({super.key, required this.icon, required this.text});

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

class _StepList extends StatelessWidget {
  const _StepList({
    required this.convoy,
    required this.savingStep,
    required this.onTapStep,
  });

  final Convoy convoy;
  final int? savingStep;
  final ValueChanged<int> onTapStep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reached = convoy.currentStep;
    final next = convoy.nextStep;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Delivery progress', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          convoy.isDelivered
              ? '${convoy.code} · Delivery complete'
              : '${convoy.code} · Tap the next step when it happens',
          key: const Key('delivery_stepper_subtitle'),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (var order = 1; order <= Convoy.totalSteps; order++)
          _StepTile(
            order: order,
            name: kDeliveryStepNames[order - 1],
            done: order <= reached,
            isNext: order == next,
            saving: order == savingStep,
            reachedAt: convoy.stepAt(order)?.reachedAt,
            isLast: order == Convoy.totalSteps,
            onTap: () => onTapStep(order),
          ),
      ],
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.order,
    required this.name,
    required this.done,
    required this.isNext,
    required this.saving,
    required this.reachedAt,
    required this.isLast,
    required this.onTap,
  });

  final int order;
  final String name;
  final bool done;
  final bool isNext;
  final bool saving;
  final DateTime? reachedAt;
  final bool isLast;
  final VoidCallback onTap;

  String get _subtitle {
    if (done) {
      return reachedAt != null ? 'Done at ${_formatTime(reachedAt!)}' : 'Done';
    }
    if (isNext) return 'Next: tap when this happens';
    return 'Locked until the step before is done';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final circleColor = done
        ? colors.primary
        : isNext
        ? colors.primaryContainer
        : colors.surfaceContainerHighest;
    final numberColor = done
        ? colors.onPrimary
        : isNext
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;

    return Semantics(
      button: true,
      label: 'Step $order of ${Convoy.totalSteps}, $name, $_subtitle',
      excludeSemantics: true,
      child: InkWell(
        key: Key('delivery_step_$order'),
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: circleColor,
                    child: saving
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: numberColor,
                            ),
                          )
                        : done
                        ? Icon(Icons.check, size: 18, color: numberColor)
                        : Text(
                            '$order',
                            style: TextStyle(
                              color: numberColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                  if (!isLast)
                    Container(
                      width: 2,
                      height: 20,
                      color: done
                          ? colors.primary
                          : colors.surfaceContainerHighest,
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontWeight: isNext ? FontWeight.bold : null,
                          color: done || isNext
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        _subtitle,
                        key: Key('delivery_step_${order}_subtitle'),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!done && !isNext)
                Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
