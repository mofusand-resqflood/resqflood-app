import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/app_routes.dart';
import '../../../services/phone_auth_service.dart';

class OtpVerifyArgs {
  final String phone;
  final String? fullName;
  final String? homeAddress;
  final bool isSignUp;
  final String role;

  const OtpVerifyArgs({
    required this.phone,
    this.fullName,
    this.homeAddress,
    this.isSignUp = false,
    this.role = 'resident',
  });
}

class OtpVerifyScreen extends StatefulWidget {
  final OtpVerifyArgs? args;
  final PhoneAuthService? authService;
  final Duration resendCooldown;

  const OtpVerifyScreen({
    super.key,
    this.args,
    this.authService,
    this.resendCooldown = const Duration(seconds: 60),
  });

  @override
  State<OtpVerifyScreen> createState() => _OtpVerifyScreenState();
}

class _OtpVerifyScreenState extends State<OtpVerifyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  late final PhoneAuthService _authService;

  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorMessage;

  Timer? _resendTimer;
  int _secondsRemaining = 60;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? PhoneAuthService();
    _startResendCooldown();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() {
      _secondsRemaining = widget.resendCooldown.inSeconds;
    });

    if (_secondsRemaining <= 0) return;

    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }

  OtpVerifyArgs get _resolvedArgs {
    if (widget.args != null) return widget.args!;
    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    if (routeArgs is OtpVerifyArgs) return routeArgs;
    if (routeArgs is Map<String, dynamic>) {
      return OtpVerifyArgs(
        phone: routeArgs['phone'] as String? ?? '',
        fullName: routeArgs['fullName'] as String?,
        homeAddress: routeArgs['homeAddress'] as String?,
        isSignUp: routeArgs['isSignUp'] as bool? ?? false,
        role: routeArgs['role'] as String? ?? 'resident',
      );
    }
    return const OtpVerifyArgs(phone: '');
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _handleVerify() async {
    if (!_formKey.currentState!.validate()) return;

    final data = _resolvedArgs;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      await _authService.verifyOtp(
        phone: data.phone,
        token: _otpController.text.trim(),
        fullName: data.isSignUp ? data.fullName : null,
        homeAddress: data.isSignUp ? data.homeAddress : null,
        role: data.role,
      );

      if (!mounted) return;
      // AuthGate listens to onAuthStateChange and routes to ResidentShell,
      // ResponderShell, or ShelterShell once we return to the root route.
      if (data.isSignUp && data.role == 'resident') {
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.householdProfile,
          (route) => route.isFirst,
        );
      } else {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on ProfileSaveException {
      if (!mounted) return;
      const msg =
          "Your account was verified, but we couldn't save your details. Please try signing up again.";
      setState(() => _errorMessage = msg);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(msg)));
    } on PhoneAuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      final friendly = _authService.mapVerifyErrorMessage(e);
      setState(() => _errorMessage = friendly);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendly),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = 'Verification failed: $e';
      setState(() => _errorMessage = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _handleResend() async {
    if (_secondsRemaining > 0 || _isResending) return;

    final data = _resolvedArgs;
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    try {
      await _authService.sendOtp(
        phone: data.phone,
        fullName: data.isSignUp ? data.fullName : null,
        homeAddress: data.isSignUp ? data.homeAddress : null,
        shouldCreateUser: data.isSignUp || data.role == 'shelter_manager',
        role: data.role,
      );
      if (!mounted) return;
      _startResendCooldown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('New verification code sent to ${data.phone}')),
      );
    } on PhoneAuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Failed to resend OTP: $e')));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _resolvedArgs;
    final isShelterManager = data.role == 'shelter_manager';
    final canResend = !_isResending && _secondsRemaining == 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Verify Phone Number')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Enter Verification Code',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Enter the 6-digit SMS code sent to ${data.phone}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 28),
                TextFormField(
                  key: const Key('otp_code_field'),
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  autofocus: true,
                  onChanged: (_) {
                    if (_errorMessage != null) {
                      setState(() => _errorMessage = null);
                    }
                  },
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(
                    fontSize: 24,
                    letterSpacing: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(
                    hintText: '\u2022\u2022\u2022\u2022\u2022\u2022',
                    counterText: '',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().length != 6) {
                      return 'Please enter the 6-digit OTP code';
                    }
                    return null;
                  },
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorMessage!,
                    key: const Key('otp_error_message'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('verify_otp_button'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed: _isVerifying ? null : _handleVerify,
                  child: _isVerifying
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          isShelterManager
                              ? 'Verify and Enter Dashboard'
                              : 'Verify & Continue',
                        ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  key: const Key('resend_otp_button'),
                  onPressed: canResend ? _handleResend : null,
                  child: Text(
                    _isResending
                        ? 'Resending code...'
                        : _secondsRemaining > 0
                        ? 'Resend code in ${_secondsRemaining}s'
                        : 'Didn\'t receive a code? Resend OTP',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
