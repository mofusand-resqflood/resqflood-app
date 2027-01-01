import 'package:flutter/material.dart';
import '../../../../core/tr.dart';
import 'post_flood_report_sheet.dart';

class IAmSafeSheet extends StatelessWidget {
  const IAmSafeSheet({
    super.key,
    required this.onSafeAtHome,
    required this.onArrivedAtPps,
    this.requestId,
  });

  final Future<void> Function() onSafeAtHome;
  final Future<void> Function() onArrivedAtPps;
  final String? requestId;

  Future<void> _confirm(
      BuildContext context, {
        required String title,
        required String message,
        required String confirmLabel,
        required Future<void> Function() onConfirm,
      }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: TrText(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const TrText('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final rootNavigator = Navigator.of(context);
      Navigator.pop(context);
      await onConfirm();
      if (rootNavigator.mounted) {
        await PostFloodReportSheet.show(
          rootNavigator.context,
          requestId: requestId,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 20),
            TrText(
              'I am safe',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Choose what best describes your situation. '
                  'This will update your active rescue request.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            _SafeOption(
              icon: Icons.home_outlined,
              title: 'Safe at Home',
              description: 'I am safe and no longer need a rescue team.',
              buttonLabel: 'Confirm I am safe at home',
              onPressed: () => _confirm(
                context,
                title: 'Confirm you are safe at home?',
                message: 'Your rescue request will be cancelled and '
                    'the assigned responder will be released.',
                confirmLabel: 'Yes, I am safe',
                onConfirm: onSafeAtHome,
              ),
            ),
            const SizedBox(height: 12),
            _SafeOption(
              icon: Icons.location_on_outlined,
              title: 'Arrived at PPS',
              description: 'I have reached a temporary relief centre (PPS).',
              buttonLabel: 'Confirm arrival at PPS',
              onPressed: () => _confirm(
                context,
                title: 'Confirm arrival at PPS?',
                message: 'Your rescue request will be closed. '
                    'You can then show your QR pass for shelter check-in.',
                confirmLabel: 'Confirm arrival',
                onConfirm: onArrivedAtPps,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafeOption extends StatelessWidget {
  const _SafeOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: colors.primary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TrText(description),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onPressed,
                child: TrText(buttonLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}