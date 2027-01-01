// ResQFlood | First Responder | Header: Panic alert button
// RQF-361: Press and hold for 2 seconds, confirm, then send my GPS and
// member details to the on-duty members of my station. Queued when offline.
// While my alert is active, tapping the button offers "Cancel alert".
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/location_service.dart';
import '../../../services/panic_alert_service.dart';

/// Reads the GPS position. Replaced by a fake in widget tests.
typedef PanicLocationReader = Future<LocationResult> Function();

class PanicButton extends StatefulWidget {
  const PanicButton({
    super.key,
    this.service,
    this.locationReader,
    this.holdDuration = const Duration(seconds: 2),
    this.locationTimeout = const Duration(seconds: 8),
  });

  /// Defaults to [PanicAlertService.instance].
  final PanicAlertService? service;

  /// Defaults to [LocationService.getCurrentLocation], which falls back to
  /// the last known position when GPS is slow or off.
  final PanicLocationReader? locationReader;

  /// How long the member must hold the button (acceptance criteria: 2 s).
  final Duration holdDuration;

  /// Do not wait for GPS longer than this. The alert is sent without a
  /// location rather than not at all.
  final Duration locationTimeout;

  @override
  State<PanicButton> createState() => _PanicButtonState();
}

class _PanicButtonState extends State<PanicButton>
    with SingleTickerProviderStateMixin {
  late final PanicAlertService _service =
      widget.service ?? PanicAlertService.instance;
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: widget.holdDuration,
  );

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _hold.addStatusListener(_onHoldStatus);
    unawaited(_service.start());
  }

  @override
  void dispose() {
    _hold
      ..removeStatusListener(_onHoldStatus)
      ..dispose();
    super.dispose();
  }

  void _onHoldStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      HapticFeedback.heavyImpact();
      _hold.reset();
      unawaited(_confirmAndSend());
    }
  }

  void _startHold() {
    if (_busy) return;
    _hold.forward(from: 0);
  }

  void _endHold() {
    if (_hold.isAnimating) {
      final heldLongEnough = _hold.value >= 1;
      _hold.reset();
      if (!heldLongEnough && mounted) {
        _showSnack('Press and hold for 2 seconds to send a panic alert.');
      }
    }
  }

  Future<void> _confirmAndSend() async {
    if (_busy || !mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          key: const Key('panic_confirm_dialog'),
          icon: Icon(Icons.sos, color: colors.error, size: 40),
          title: const Text('Send panic alert?'),
          content: const Text(
            'Your GPS location and member details will be sent to all '
            'on-duty members of your station. If you are offline, the alert '
            'is saved and sent when you reconnect.',
          ),
          actions: [
            TextButton(
              key: const Key('panic_confirm_no'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text("Don't send"),
            ),
            FilledButton(
              key: const Key('panic_confirm_yes'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Send alert'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    await _send();
  }

  Future<LocationResult?> _readLocation() async {
    final reader =
        widget.locationReader ?? () => LocationService().getCurrentLocation();
    try {
      return await reader().timeout(widget.locationTimeout);
    } catch (_) {
      return null;
    }
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      final result = await _readLocation();
      final location = result?.location;

      final outcome = await _service.send(
        latitude: location?.latitude,
        longitude: location?.longitude,
        accuracyMeters: location?.accuracyMeters,
        isLastKnownLocation: location?.isLastKnown ?? false,
      );

      if (!mounted) return;
      final noGps = location == null
          ? ' GPS was not available, so no location was attached. '
                'Tell your station where you are by radio.'
          : '';
      _showSnack(
        outcome == PanicSendOutcome.sent
            ? 'Panic alert sent to your station.$noGps'
            : 'No connection. Panic alert saved and will send when you '
                  'reconnect. Use radio if you can.$noGps',
      );
    } on PanicAlertException catch (error) {
      if (mounted) await _showManualFallback(error.message);
    } catch (error) {
      if (mounted) await _showManualFallback('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAndCancel(String clientId) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('panic_cancel_dialog'),
        title: const Text('Cancel panic alert?'),
        content: const Text(
          'Only cancel if you are safe and no longer need backup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep alert'),
          ),
          FilledButton(
            key: const Key('panic_cancel_confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancel alert'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final outcome = await _service.cancel(clientId);
      if (!mounted) return;
      _showSnack(
        outcome == PanicCancelOutcome.cancelled
            ? 'Panic alert cancelled.'
            : 'No connection. The cancel will be sent when you reconnect.',
      );
    } on PanicAlertException catch (error) {
      if (mounted) _showSnack('Could not cancel: ${error.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Rule-based fallback when the server refuses the alert.
  Future<void> _showManualFallback(String reason) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('panic_fallback_dialog'),
        icon: const Icon(Icons.radio, size: 36),
        title: const Text('Panic alert not sent'),
        content: Text(
          'Call your station by radio or phone now and give your location.'
          '\n\nReason: $reason',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ValueListenableBuilder<QueuedPanicAlert?>(
      valueListenable: _service.activeAlert,
      builder: (context, active, _) {
        if (active != null) {
          final waiting = !active.sent;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Tooltip(
              message: waiting
                  ? 'Panic alert queued (offline). Tap to cancel.'
                  : 'Panic alert active. Tap to cancel.',
              child: FilledButton.icon(
                key: const Key('panic_cancel_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _busy
                    ? null
                    : () => _confirmAndCancel(active.clientId),
                icon: Icon(waiting ? Icons.cloud_off : Icons.sos),
                label: Text(waiting ? 'Queued' : 'Cancel'),
              ),
            ),
          );
        }

        return Semantics(
          button: true,
          label: 'Panic alert. Press and hold for 2 seconds.',
          child: Tooltip(
            message: 'Hold 2 s to send a panic alert',
            child: Listener(
              key: const Key('panic_button'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _startHold(),
              onPointerUp: (_) => _endHold(),
              onPointerCancel: (_) => _endHold(),
              child: SizedBox(
                width: 48,
                height: 48,
                child: AnimatedBuilder(
                  animation: _hold,
                  builder: (context, _) => Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 38,
                        height: 38,
                        child: CircularProgressIndicator(
                          value: _busy ? null : _hold.value,
                          strokeWidth: 3,
                          color: colors.error,
                          backgroundColor: colors.error.withValues(alpha: 0.15),
                        ),
                      ),
                      Icon(Icons.sos, color: colors.error),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
