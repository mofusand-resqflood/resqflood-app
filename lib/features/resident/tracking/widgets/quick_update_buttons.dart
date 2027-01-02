import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../models/offline_item.dart';
import '../../../../services/case_update_service.dart';
import '../../../../services/connectivity_service.dart';
import '../../../../services/local_database.dart';
import '../../../../services/offline_queue_service.dart';
import '../../../../services/sms_service.dart';
import '../../../../core/tr.dart';

/// RQF-318: the four one-tap updates a resident can send to the rescue team.
enum QuickUpdateType {
  waterRising(
    label: 'Water Rising',
    message: 'The water level is rising at our location.',
    icon: Icons.water,
    color: Colors.blue,
  ),
  someoneInjured(
    label: 'Someone Injured',
    message: 'Someone here is injured and needs medical help.',
    icon: Icons.personal_injury_outlined,
    color: Colors.red,
  ),
  needMedicine(
    label: 'Need Medicine',
    message: 'We need medicine.',
    icon: Icons.medication_outlined,
    color: Colors.purple,
  ),
  weHaveMoved(
    label: 'We Have Moved',
    message: 'We have moved away from the location in our request.',
    icon: Icons.directions_walk,
    color: Colors.teal,
  );

  const QuickUpdateType({
    required this.label,
    required this.message,
    required this.icon,
    required this.color,
  });

  final String label;
  final String message;
  final IconData icon;
  final Color color;
}

/// Sends a note-only update online (case_updates insert).
typedef QuickUpdateSender = Future<void> Function(
  String requestId,
  String note,
);

/// Saves an update in the offline queue. Returns the local row id (0 = not saved).
typedef QuickUpdateQueuer = Future<int> Function({
  required String clientId,
  required String payload,
  required DateTime createdAt,
});

/// The result of the last tap, shown inside the card.
class QuickUpdateResult {
  const QuickUpdateResult({
    required this.type,
    required this.time,
    required this.queued,
    required this.clientId,
  });

  final QuickUpdateType type;
  final DateTime time;
  final bool queued;
  final String clientId;
}

class QuickUpdateButtons extends StatefulWidget {
  const QuickUpdateButtons({
    super.key,
    required this.requestId,
    this.sendUpdate,
    this.queueUpdate,
    this.checkConnection,
    this.smsService,
    this.clock,
    this.sendTimeout = const Duration(seconds: 15),
  });

  final String requestId;

  /// Optional overrides, used by widget tests.
  final QuickUpdateSender? sendUpdate;
  final QuickUpdateQueuer? queueUpdate;
  final Future<bool> Function()? checkConnection;
  final SmsService? smsService;
  final DateTime Function()? clock;
  final Duration sendTimeout;

  /// Formats the time shown to the resident, e.g. "5:05 PM".
  static String formatTime(DateTime time) {
    return DateFormat('h:mm a').format(time.toLocal());
  }

  /// Formats the full timestamp written into the update, e.g.
  /// "9 Dec 2026, 5:05 PM (UTC+08:00)".
  static String formatTimestamp(DateTime time) {
    final local = time.toLocal();
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.inHours.abs().toString().padLeft(2, '0');
    final minutes = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');

    return '${DateFormat('d MMM yyyy, h:mm a').format(local)} '
        '(UTC$sign$hours:$minutes)';
  }

  /// The note saved in case_updates. The [ref:...] tag lets the offline
  /// sync skip an update that already reached the server.
  static String buildNote({
    required QuickUpdateType type,
    required DateTime tappedAt,
    required String clientId,
  }) {
    return [
      'QUICK UPDATE: ${type.label}',
      type.message,
      'Tapped at: ${formatTimestamp(tappedAt)}',
      '[ref:$clientId]',
    ].join('\n');
  }

  /// SMS text used when the resident chooses to send a queued update by SMS.
  static String buildSmsTemplate({
    required String requestId,
    required QuickUpdateType type,
    required DateTime tappedAt,
  }) {
    return [
      'RESQFLOOD UPDATE',
      'Case: $requestId',
      'Update: ${type.label}',
      type.message,
      'Time: ${formatTimestamp(tappedAt)}',
    ].join('\n');
  }

  @override
  State<QuickUpdateButtons> createState() => _QuickUpdateButtonsState();
}

class _QuickUpdateButtonsState extends State<QuickUpdateButtons> {
  QuickUpdateType? _sending;
  QuickUpdateResult? _lastResult;

  SmsService get _sms => widget.smsService ?? SmsService();

  DateTime _now() => (widget.clock ?? DateTime.now)();

  Future<bool> _isOnline() async {
    try {
      final check =
          widget.checkConnection ?? ConnectivityService().checkConnection;
      return await check();
    } catch (_) {
      // If the check fails, try the network anyway; a failed send is queued.
      return true;
    }
  }

  Future<void> _sendOnline(String note) {
    final send = widget.sendUpdate ??
        (String requestId, String text) =>
            CaseUpdateService.instance.addResidentUpdate(
              requestId: requestId,
              note: text,
            );

    return send(widget.requestId, note).timeout(widget.sendTimeout);
  }

  Future<int> _queue({
    required String clientId,
    required QuickUpdateType type,
    required String note,
    required DateTime tappedAt,
  }) {
    final payload = jsonEncode({
      'request_id': widget.requestId,
      'update_type': type.name,
      'note': note,
      'tapped_at': tappedAt.toUtc().toIso8601String(),
    });

    final queue = widget.queueUpdate ??
        ({
          required String clientId,
          required String payload,
          required DateTime createdAt,
        }) =>
            OfflineQueueService.instance.addToQueue(
              requestType: OfflineItemType.update.value,
              payload: payload,
              clientId: clientId,
              createdAt: createdAt,
            );

    return queue(
      clientId: clientId,
      payload: payload,
      createdAt: tappedAt,
    );
  }

  Future<void> _sendUpdate(QuickUpdateType type) async {
    if (_sending != null) return;

    setState(() => _sending = type);

    final tappedAt = _now();
    final clientId = LocalDatabase.generateFixedId();
    final note = QuickUpdateButtons.buildNote(
      type: type,
      tappedAt: tappedAt,
      clientId: clientId,
    );

    QuickUpdateResult? result;
    String? errorMessage;

    try {
      var queued = true;

      if (await _isOnline()) {
        try {
          await _sendOnline(note);
          queued = false;
        } on PostgrestException {
          // The server answered and refused (for example, the request is
          // closed). Queuing would not help, so show the error instead.
          rethrow;
        } on ArgumentError {
          rethrow;
        } catch (_) {
          // Network error or timeout: fall back to the offline queue.
          queued = true;
        }
      }

      if (queued) {
        final id = await _queue(
          clientId: clientId,
          type: type,
          note: note,
          tappedAt: tappedAt,
        );

        if (id <= 0) {
          throw StateError('The update could not be saved on this device.');
        }
      }

      result = QuickUpdateResult(
        type: type,
        time: tappedAt,
        queued: queued,
        clientId: clientId,
      );
    } on PostgrestException {
      errorMessage = 'The rescue team could not accept this update. '
          'Your request may no longer be active.';
    } catch (_) {
      errorMessage = 'Unable to send "${type.label}". Please try again.';
    }

    if (!mounted) return;

    setState(() {
      _sending = null;
      if (result != null) _lastResult = result;
    });

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    if (result == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(errorMessage ?? 'Unable to send update.'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final time = QuickUpdateButtons.formatTime(result.time);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result.queued
              ? '"${type.label}" saved at $time. '
                    'It will send automatically when you are back online.'
              : '"${type.label}" sent to the rescue team at $time.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _sendBySms(QuickUpdateResult result) async {
    final body = QuickUpdateButtons.buildSmsTemplate(
      requestId: widget.requestId,
      type: result.type,
      tappedAt: result.time,
    );

    var opened = false;

    try {
      final uri = Uri.parse(
        'sms:${_sms.recipient}?body=${Uri.encodeComponent(body)}',
      );
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }

    if (!mounted || opened) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'This device could not open an SMS app. '
          'Your update stays queued and will send when you are online.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildButton(QuickUpdateType type) {
    final isThisSending = _sending == type;

    return SizedBox(
      height: 72,
      child: OutlinedButton(
        key: ValueKey('quick_update_${type.name}'),
        onPressed: _sending != null ? null : () => _sendUpdate(type),
        style: OutlinedButton.styleFrom(
          foregroundColor: type.color,
          side: BorderSide(color: type.color.withValues(alpha: 0.6)),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isThisSending)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(type.icon, size: 24),
            const SizedBox(height: 6),
            Text(
              type.label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLastResult(QuickUpdateResult result) {
    final time = QuickUpdateButtons.formatTime(result.time);
    final color = result.queued ? Colors.deepOrange : Colors.green;

    return Container(
      key: const ValueKey('quick_update_last_result'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                result.queued ? Icons.schedule : Icons.check_circle,
                color: color,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.queued
                      ? '${result.type.label}: queued at $time'
                      : '${result.type.label}: sent at $time',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (result.queued) ...[
            const SizedBox(height: 6),
            const Text(
              'You are offline. This update is saved on your phone and will '
              'send automatically when you are back online.',
            ),
            if (_sms.isConfigured) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                key: const ValueKey('quick_update_sms'),
                onPressed: () => _sendBySms(result),
                icon: const Icon(Icons.sms_outlined),
                label: const TrText(
'Send by SMS now'),
              ),
            ],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const types = QuickUpdateType.values;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.campaign_outlined, color: Colors.blue),
                SizedBox(width: 10),
                Expanded(
                  child: TrText(
'QUICK UPDATES',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TrText(
'Tap once to tell your rescue team what has changed.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _buildButton(types[0])),
                const SizedBox(width: 10),
                Expanded(child: _buildButton(types[1])),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _buildButton(types[2])),
                const SizedBox(width: 10),
                Expanded(child: _buildButton(types[3])),
              ],
            ),
            if (_lastResult != null) _buildLastResult(_lastResult!),
          ],
        ),
      ),
    );
  }
}