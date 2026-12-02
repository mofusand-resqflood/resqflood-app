import 'package:flutter/material.dart';

import '../../core/app_routes.dart';
import '../../services/biometric_service.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  late final Future<bool> _canUnlock =
      BiometricService().canUnlockWithBiometrics();

  Widget _role(
    String title,
    String description,
    IconData icon,
    String route,
  ) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(description),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).pushNamed(route),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Role Selection')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Welcome to ResQFlood',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Choose how to sign in. Your verified account determines your access.',
        ),
        const SizedBox(height: 24),
        _role(
          'Resident',
          'Request help and track your SOS.',
          Icons.home_outlined,
          AppRoutes.welcome,
        ),
        _role(
          'First Responder',
          'Use your administrator-issued credentials.',
          Icons.emergency_outlined,
          AppRoutes.responderLogin,
        ),
        _role(
          'Shelter Manager',
          'Verify your phone number; approval is required.',
          Icons.night_shelter_outlined,
          AppRoutes.shelterLogin,
        ),
        FutureBuilder<bool>(
          future: _canUnlock,
          builder: (context, snapshot) => snapshot.data == true
              ? TextButton.icon(
                  onPressed: () => Navigator.of(context)
                      .pushNamed(AppRoutes.responderUnlock),
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Unlock saved responder session'),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );
}
