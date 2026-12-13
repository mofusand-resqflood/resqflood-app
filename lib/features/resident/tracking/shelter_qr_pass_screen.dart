import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class ShelterQrPassScreen extends StatelessWidget {
  const ShelterQrPassScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final token = ModalRoute.of(context)?.settings.arguments as String?;

    return Scaffold(
      appBar: AppBar(title: const Text('PPS Shelter QR Pass')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: token == null || token.isEmpty
              ? const Text(
                  'Your shelter pass is unavailable. Please contact the '
                  'shelter team for assistance.',
                  textAlign: TextAlign.center,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Colors.green,
                      size: 56,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'You have confirmed your arrival',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Show this QR pass to the PPS registration team.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    QrImageView(
                      data: token,
                      version: QrVersions.auto,
                      size: 240,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Keep this pass available for shelter check-in.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
