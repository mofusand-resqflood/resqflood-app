
import 'package:flutter/material.dart';

import '../../../../services/case_update_service.dart';

class IAmSafeSheet extends StatefulWidget {
  final String requestId;

  const IAmSafeSheet({
    super.key,
    required this.requestId,
  });

  static Future<bool?> show(
      BuildContext context, {
        required String requestId,
      }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => IAmSafeSheet(requestId: requestId),
    );
  }

  @override
  State<IAmSafeSheet> createState() => _IAmSafeSheetState();
}

class _IAmSafeSheetState extends State<IAmSafeSheet> {
  bool _sending = false;

  Future<void> _confirmSafe() async {
    if (_sending) return;

    setState(() => _sending = true);

    try {
      await CaseUpdateService.instance.addResidentUpdate(
        requestId: widget.requestId,
        note: 'Resident reports being safe at this time. '
            'Please confirm whether rescue assistance is still required.',
      );

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Unable to send your safety update. Please try again.',
          ),
        ),
      );

      setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.health_and_safety_outlined,
            size: 44,
            color: Colors.green,
          ),
          const SizedBox(height: 16),
          Text(
            'Are you safe?',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'This will notify the response team that you report being safe. '
                'Your rescue request will remain active until the response team '
                'updates it. If you still need assistance, tell the team.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _sending ? null : _confirmSafe,
            icon: _sending
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : const Icon(Icons.check_circle_outline),
            label: Text(
              _sending ? 'Sending update...' : 'Yes, I am safe',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _sending
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('Go back'),
          ),
        ],
      ),
    );
  }
}
