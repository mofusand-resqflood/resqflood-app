// ResQFlood | First Responder | Auth: Biometric unlock with PIN fallback
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/biometric_service.dart';
import '../responder_shell.dart';
import 'tactical_login_screen.dart';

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
  State<BiometricUnlockScreen> createState() => _BiometricUnlockScreenState();
}

class _BiometricUnlockScreenState extends State<BiometricUnlockScreen> {
  late final BiometricService _biometricService;

  SavedResponderSession? _savedSession;
  bool _hasFace = false;
  bool _isAuthenticating = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _biometricService = widget.biometricService ?? BiometricService();
    _initialize();
  }

  Future<void> _initialize() async {
    final saved = await _biometricService.readSavedSession();
    final types = await _biometricService.getAvailableBiometrics();

    if (!mounted) return;
    setState(() {
      _savedSession = saved;
      _hasFace = types.contains(BiometricType.face);
    });

    if (widget.autoPrompt) {
      await _triggerBiometricUnlock();
    }
  }

  Future<void> _triggerBiometricUnlock() async {
    if (_isAuthenticating) return;

    setState(() {
      _isAuthenticating = true;
      _statusMessage = null;
    });

    final restoredSession = await _biometricService.unlockSavedSession();

    if (!mounted) return;
    setState(() {
      _isAuthenticating = false;
    });

    if (restoredSession != null) {
      if (widget.onUnlocked != null) {
        widget.onUnlocked!(restoredSession);
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const ResponderShell()),
              (_) => false,
        );
      }
      return;
    }

    setState(() {
      _statusMessage =
      'Biometric verification was not completed or your saved session expired. Try again or unlock with your 6-digit PIN.';
    });
  }

  void _handleFallbackToPin() {
    if (widget.onFallbackToPin != null) {
      widget.onFallbackToPin!();
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const TacticalLoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final responderTitle = _savedSession?.fullName?.isNotEmpty == true
        ? _savedSession!.fullName!
        : 'First Responder';

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: Icon(
                    Icons.shield_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  label: const Text('RESQFLOOD RESPONDER'),
                ),
              ),
              const Spacer(),
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _hasFace ? Icons.face_unlock_outlined : Icons.fingerprint,
                    size: 52,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Quick Biometric Unlock',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Unlock your saved responder session with ${_hasFace ? 'face recognition or fingerprint' : 'your fingerprint'}.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (_savedSession != null) ...[
                const SizedBox(height: 20),
                Card(
                  elevation: 0,
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        Text(
                          responderTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Station ${_savedSession!.stationId}  •  ID ${_savedSession!.memberId}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: colors.onErrorContainer,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _statusMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              FilledButton.icon(
                onPressed: _isAuthenticating ? null : _triggerBiometricUnlock,
                icon: _isAuthenticating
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
                  _isAuthenticating
                      ? 'Waiting for Biometric...'
                      : 'Unlock with ${_hasFace ? 'Face / Fingerprint' : 'Fingerprint'}',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isAuthenticating ? null : _handleFallbackToPin,
                icon: const Icon(Icons.dialpad),
                label: const Text('Use 6-Digit PIN Instead'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}