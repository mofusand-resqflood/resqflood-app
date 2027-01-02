import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/biometric_service.dart';

class BiometricUnlockScreen extends StatefulWidget {
  const BiometricUnlockScreen({
    super.key,
    this.biometricService,
    this.onUnlocked,
    this.onFallbackToPin,
    this.autoPrompt = true,
  });

  final BiometricService? biometricService;
  final ValueChanged<Session>? onUnlocked;
  final VoidCallback? onFallbackToPin;
  final bool autoPrompt;

  @override
  State<BiometricUnlockScreen> createState() =>
      _BiometricUnlockScreenState();
}

class _BiometricUnlockScreenState extends State<BiometricUnlockScreen> {
  late final BiometricService _service =
      widget.biometricService ?? BiometricService();

  SavedResponderSession? _saved;
  bool _hasFace = false;
  bool _authenticating = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final saved = await _service.readSavedSession();
    final types = await _service.getAvailableBiometrics();

    if (!mounted) return;
    setState(() {
      _saved = saved;
      _hasFace = types.contains(BiometricType.face);
    });

    if (widget.autoPrompt) await _unlock();
  }

  Future<void> _unlock() async {
    if (_authenticating) return;

    setState(() {
      _authenticating = true;
      _message = null;
    });

    final restored = await _service.unlockSavedSession();
    if (!mounted) return;
    setState(() => _authenticating = false);

    if (restored != null) {
      if (widget.onUnlocked != null) {
        widget.onUnlocked!(restored);
      } else {
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/',
          (_) => false,
        );
      }
      return;
    }

    setState(() {
      _message =
          'Biometric verification was not completed or your saved session '
          'expired. Try again or unlock with your 6-digit PIN.';
    });
  }

  void _pin() {
    if (widget.onFallbackToPin != null) {
      widget.onFallbackToPin!();
      return;
    }

    Navigator.of(context).pushNamedAndRemoveUntil(
      '/responder/login',
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: Icon(Icons.shield_outlined, size: 18),
                  label: Text('RESQFLOOD RESPONDER'),
                ),
              ),
              const Spacer(),
              Icon(
                _hasFace
                    ? Icons.face_unlock_outlined
                    : Icons.fingerprint,
                size: 80,
              ),
              const SizedBox(height: 24),
              Text(
                'Quick Biometric Unlock',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Unlock your saved responder session with '
                '${_hasFace ? 'face recognition or fingerprint' : 'your fingerprint'}.',
                textAlign: TextAlign.center,
              ),
              if (_saved != null) ...[
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        Text(
                          _saved!.fullName?.isNotEmpty == true
                              ? _saved!.fullName!
                              : 'First Responder',
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Station ${_saved!.stationId}'
                          '  •  ID ${_saved!.memberId}',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 16),
                Text(_message!, textAlign: TextAlign.center),
              ],
              const Spacer(),
              FilledButton.icon(
                onPressed: _authenticating ? null : _unlock,
                icon: _authenticating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _hasFace
                            ? Icons.face_unlock_outlined
                            : Icons.fingerprint,
                      ),
                label: Text(
                  _authenticating
                      ? 'Waiting for Biometric...'
                      : 'Unlock with ${_hasFace ? 'Face / Fingerprint' : 'Fingerprint'}',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _authenticating ? null : _pin,
                icon: const Icon(Icons.dialpad),
                label: const Text('Use 6-Digit PIN Instead'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
