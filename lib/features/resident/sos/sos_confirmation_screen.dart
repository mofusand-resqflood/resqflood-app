import 'package:flutter/material.dart';

import '../../../core/app_routes.dart';
import '../../../services/sos_service.dart';

class SosConfirmationScreen extends StatelessWidget {
  const SosConfirmationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final arguments = ModalRoute.of(context)?.settings.arguments;

    final result = arguments is SosSubmissionResult ? arguments : null;

    final queued = result?.isQueued ?? true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rescue request'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            Icon(
              queued ? Icons.cloud_upload_outlined : Icons.check_circle_outline,
              size: 80,
              color: queued ? Colors.orange.shade800 : Colors.green,
            ),
            const SizedBox(height: 24),
            Text(
              queued
                  ? 'Saved — confirmation pending'
                  : 'Request received by server',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Text(
              queued
                  ? 'Your request is saved on this device. Server receipt '
                        'has not been confirmed. It will be retried while '
                        'you are signed in and the app is running.'
                  : 'The ResQFlood server confirmed your request. '
                        'This does not mean a responder has been assigned.',
              textAlign: TextAlign.center,
            ),
            if (result != null) ...[
              const SizedBox(height: 24),
              const Text(
                'Case ID',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SelectableText(result.id, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const Text(
                'Use this same case ID when contacting responders.',
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.shell,
                  (_) => false,
                );
              },
              child: const Text('Return to Home'),
            ),
            if (!queued)
              TextButton(
                onPressed: () {
                  Navigator.pushNamed(context, AppRoutes.activeRequest);
                },
                child: const Text('View active request'),
              ),
          ],
        ),
      ),
    );
  }
}
