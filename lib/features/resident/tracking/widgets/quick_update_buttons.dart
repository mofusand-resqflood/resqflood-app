
import 'package:flutter/material.dart';

import '../../../../services/case_update_service.dart';

class QuickUpdateButtons extends StatefulWidget {
  final String requestId;

  const QuickUpdateButtons({
    super.key,
    required this.requestId,
  });

  @override
  State<QuickUpdateButtons> createState() => _QuickUpdateButtonsState();
}

class _QuickUpdateButtonsState extends State<QuickUpdateButtons> {
  bool _isSending = false;

  static const List<String> _updates = [
    'I need medical assistance.',
    'My location has changed.',
    'There are more people who need help.',
    'I need additional assistance.',
    'I am safe for now.',
  ];

  Future<void> _sendUpdate(String message) async {
    if (_isSending) return;

    setState(() => _isSending = true);

    try {
      await CaseUpdateService.instance.addResidentUpdate(
        requestId: widget.requestId,
        note: message,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Update sent to the response team.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to send update: $error'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.message_outlined, color: Colors.blue),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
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
            Text(
              'Send a quick message to your response team.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            ..._updates.map(
                  (message) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _isSending
                        ? null
                        : () => _sendUpdate(message),
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.send_outlined, size: 17),
                        const SizedBox(width: 10),
                        Expanded(child: Text(message)),
                        if (_isSending)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
