// ResQFlood | First Responder | Requests: Accept Mission button (RQF-450)
//
// The button of RQF-370. It is off from the first tap until there is an
// answer, and stays off when the mission is accepted.
import 'package:flutter/material.dart';

import '../../../../core/app_error.dart';
import '../../../../services/mission_accept_service.dart';

class AcceptMissionButton extends StatefulWidget {
  const AcceptMissionButton({super.key, required this.caseId, this.service});

  final String caseId;

  /// Tests pass a fake service. The app uses the real one.
  final MissionAcceptService? service;

  @override
  State<AcceptMissionButton> createState() => _AcceptMissionButtonState();
}

class _AcceptMissionButtonState extends State<AcceptMissionButton> {
  late final MissionAcceptService _service =
      widget.service ?? MissionAcceptService();
  bool _sending = false;
  bool _accepted = false;
  AppError? _error;

  Future<void> _accept() async {
    if (_sending || _accepted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });

    AppError? error;
    AcceptOutcome? outcome;
    try {
      outcome = await _service.accept(widget.caseId);
    } catch (e) {
      error = AppError.from(
        e,
        fallback: 'The mission could not be accepted. Please try again.',
      );
    }

    // The case may already have moved on, and then this button is gone.
    if (outcome != null) {
      final accepted = outcome == AcceptOutcome.accepted;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            accepted
                ? 'MISSION ACCEPTED. Proceed to location.'
                : 'ABORT: Another unit has taken this mission.',
          ),
          backgroundColor: accepted ? Colors.green : Colors.red,
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _accepted = outcome == AcceptOutcome.accepted;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final off = _sending || _accepted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 60, // Large button for gloves.
          child: FilledButton(
            key: const Key('accept_mission_button'),
            onPressed: off ? null : _accept,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_sending)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                else
                  const Icon(Icons.check_circle, size: 28),
                const SizedBox(width: 12),
                Text(
                  _sending
                      ? 'ACCEPTING...'
                      : _accepted
                      ? 'MISSION ACCEPTED'
                      : 'ACCEPT MISSION',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AppErrorBanner(error: _error!),
        ],
      ],
    );
  }
}
