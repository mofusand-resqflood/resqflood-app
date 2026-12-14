import 'package:flutter/material.dart';

import '../../../core/app_routes.dart';
import '../../../services/member_auth_service.dart';
import 'widgets/pin_keypad.dart';

class TacticalLoginScreen extends StatefulWidget {
  const TacticalLoginScreen({super.key});

  @override
  State<TacticalLoginScreen> createState() =>
      _TacticalLoginScreenState();
}

class _TacticalLoginScreenState extends State<TacticalLoginScreen> {
  final _stationController = TextEditingController();
  final _memberController = TextEditingController();
  final _pinController = TextEditingController();

  late final MemberAuthService _authService = MemberAuthService();

  bool _isLoading = false;
  String? _errorMessage;

  void _addDigit(String digit) {
    if (_pinController.text.length >= 6) return;

    setState(() {
      _pinController.text += digit;
      _errorMessage = null;
    });
  }

  void _removeDigit() {
    if (_pinController.text.isEmpty) return;

    setState(() {
      _pinController.text = _pinController.text.substring(
        0,
        _pinController.text.length - 1,
      );
      _errorMessage = null;
    });
  }

  void _clearPin() {
    setState(() {
      _pinController.clear();
      _errorMessage = null;
    });
  }

  Future<void> _login() async {
    if (_isLoading) return;

    if (_stationController.text.trim().isEmpty ||
        _memberController.text.trim().isEmpty ||
        _pinController.text.length != 6) {
      setState(() {
        _errorMessage =
            'Enter your Station ID, Member ID and six-digit PIN.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await _authService.signIn(
        stationId: _stationController.text,
        memberId: _memberController.text,
        pin: _pinController.text,
      );

      if (!mounted) return;

      // Authentication has created a real Supabase session.
      // The responder route remains protected by AuthGate.
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.responder,
        (route) => false,
      );
    } on MemberAuthException catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.message;
        _pinController.clear();
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _errorMessage =
            'Unable to sign in. Please try again.';
        _pinController.clear();
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _stationController.dispose();
    _memberController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  InputDecoration _fieldDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70),
      filled: true,
      fillColor: const Color(0xFF263238),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF455A64)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Colors.greenAccent,
          width: 2,
        ),
      ),
    );
  }

  Widget _buildPinIndicators() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(6, (index) {
        final entered = index < _pinController.text.length;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 9),
          width: 17,
          height: 17,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: entered
                ? Colors.greenAccent
                : Colors.transparent,
            border: Border.all(
              color: Colors.greenAccent,
              width: 1.5,
            ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF172126),
      appBar: AppBar(
        title: const Text('Responder Login'),
        backgroundColor: const Color(0xFF172126),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 64,
                    color: Colors.greenAccent,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'RESPONDER ACCESS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Sign in using your assigned station credentials.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 32),

                  TextField(
                    controller: _stationController,
                    enabled: !_isLoading,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('Station ID'),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: _memberController,
                    enabled: !_isLoading,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('Member ID'),
                  ),
                  const SizedBox(height: 28),

                  const Text(
                    'ENTER SIX-DIGIT PIN',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),

                  _buildPinIndicators(),

                  const SizedBox(height: 24),

                  PinKeypad(
                    enabled: !_isLoading,
                    onDigit: _addDigit,
                    onBackspace: _removeDigit,
                    onClear: _clearPin,
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.redAccent,
                        ),
                      ),
                      child: Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.redAccent,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _isLoading ? null : _login,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF147D70),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'SIGN IN',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'Access is restricted to provisioned responder accounts.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
