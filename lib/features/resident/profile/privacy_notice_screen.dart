// Privacy notice (PDPA) shown at sign up and from the profile.
import 'package:flutter/material.dart';

class PrivacyNoticeScreen extends StatelessWidget {
  const PrivacyNoticeScreen({super.key});

  static const List<(String, String)> _sections = [
    (
      'What we collect',
      'Your name, phone number, home address, household details, health and '
          'mobility notes, location, and the photos you send with a request.',
    ),
    (
      'Why we collect it',
      'To rescue you, to check you into a relief centre (PPS), and to plan '
          'flood aid.',
    ),
    (
      'Who can see it',
      'Approved rescue responders and Shelter Managers, only as their job '
          'needs. Text you type to the AI assistant is processed by an AI '
          'service.',
    ),
    (
      'Your choices',
      'You can turn location sharing off, correct your details in Profile, '
          'and ask for your account to be deleted.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy notice')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final (title, body) in _sections) ...[
            Text(title, style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(body),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
