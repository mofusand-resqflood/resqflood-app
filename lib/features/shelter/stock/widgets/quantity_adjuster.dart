// ResQFlood | Shelter Manager | Stock: -10, +10 and manual quantity
import 'package:flutter/material.dart';

import '../../../../services/stock_service.dart';

/// RQF-418: change a stock quantity with -10 / +10 or by typing a total.
///
/// The buttons call [onStep] with the change (-10 or +10). A typed number
/// is checked here (empty, not a number, negative) and then sent to [onSet].
/// Both callbacks throw an Exception with a message to show.
class QuantityAdjuster extends StatefulWidget {
  const QuantityAdjuster({
    super.key,
    required this.quantity,
    required this.unit,
    this.onStep,
    this.onSet,
    this.enabled = true,
    this.step = 10,
  });

  final int quantity;
  final String unit;
  final Future<void> Function(int delta)? onStep;
  final Future<void> Function(int newQuantity)? onSet;
  final bool enabled;
  final int step;

  @override
  State<QuantityAdjuster> createState() => _QuantityAdjusterState();
}

class _QuantityAdjusterState extends State<QuantityAdjuster> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.quantity.toString());
  }

  @override
  void didUpdateWidget(covariant QuantityAdjuster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.quantity != widget.quantity && !_focusNode.hasFocus) {
      _controller.text = widget.quantity.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _step(int delta) async {
    if (widget.quantity + delta < 0) {
      setState(() => _error = 'Quantity cannot go below 0.');
      return;
    }
    final onStep = widget.onStep;
    if (onStep == null) return;
    await _run(() => onStep(delta));
  }

  Future<void> _submitTyped() async {
    final int value;
    try {
      value = StockService.parseQuantity(_controller.text);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      return;
    }
    final onSet = widget.onSet;
    if (onSet == null) return;
    await _run(() => onSet(value));
  }

  @override
  Widget build(BuildContext context) {
    final canUse = widget.enabled && !_busy;
    final canDecrease = canUse && widget.quantity >= widget.step;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _StepButton(
              key: const Key('quantity_adjuster_minus'),
              label: '-${widget.step}',
              icon: Icons.remove,
              onPressed: canDecrease ? () => _step(-widget.step) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const Key('quantity_adjuster_field'),
                controller: _controller,
                focusNode: _focusNode,
                enabled: canUse,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  suffixText: widget.unit,
                  errorText: _error,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                ),
                onSubmitted: (_) => _submitTyped(),
              ),
            ),
            const SizedBox(width: 12),
            _StepButton(
              key: const Key('quantity_adjuster_plus'),
              label: '+${widget.step}',
              icon: Icons.add,
              onPressed: canUse ? () => _step(widget.step) : null,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Use -10 / +10 or type the new total quantity.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ),
            TextButton(
              key: const Key('quantity_adjuster_set_button'),
              onPressed: canUse ? _submitTyped : null,
              child: const Text('Set'),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      height: 52,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
