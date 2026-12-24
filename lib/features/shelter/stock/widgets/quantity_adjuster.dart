import 'package:flutter/material.dart';

class QuantityAdjuster extends StatefulWidget {
  const QuantityAdjuster({
    super.key,
    required this.quantity,
    required this.unit,
    this.onChanged,
    this.enabled = true,
    this.step = 10,
  });

  final int quantity;
  final String unit;

  /// Called with a validated, non-negative new quantity.
  final Future<void> Function(int newQuantity)? onChanged;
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

  Future<void> _apply(int newQuantity) async {
    if (_busy) return;

    if (newQuantity < 0) {
      setState(() => _error = 'Quantity cannot be negative.');
      return;
    }

    if (widget.onChanged == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.onChanged!(newQuantity);
      if (mounted) {
        _controller.text = newQuantity.toString();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _subtractStep() {
    final target = widget.quantity - widget.step;
    if (target < 0) {
      setState(() => _error = 'Quantity cannot go below 0.');
      return;
    }
    _apply(target);
  }

  void _addStep() {
    _apply(widget.quantity + widget.step);
  }

  void _submitTyped() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 'Enter a quantity.');
      return;
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) {
      setState(() => _error = 'Enter a valid number.');
      return;
    }
    if (parsed < 0) {
      setState(() => _error = 'Quantity cannot be negative.');
      return;
    }
    _apply(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final canDecrease =
        widget.enabled && !_busy && widget.quantity >= widget.step;
    final canIncrease = widget.enabled && !_busy;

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
              onPressed: canDecrease ? _subtractStep : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const Key('quantity_adjuster_field'),
                controller: _controller,
                focusNode: _focusNode,
                enabled: widget.enabled && !_busy,
                keyboardType:
                const TextInputType.numberWithOptions(signed: true),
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
              onPressed: canIncrease ? _addStep : null,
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
              onPressed: _busy ? null : _submitTyped,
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