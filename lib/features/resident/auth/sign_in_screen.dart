import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/app_routes.dart';
import '../../../services/phone_auth_service.dart';
import 'otp_verify_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.authService});

  /// Optional phone service, used by tests. The default is the real one.
  final PhoneAuthService? authService;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  late final PhoneAuthService _authService;

  bool _isLoading = false;
  bool _accountNotFound = false;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? PhoneAuthService();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _accountNotFound = false;
    });

    final formattedPhone = _authService.formatMalaysianPhone(
      _phoneController.text.trim(),
    );

    try {
      await _authService.sendOtp(
        phone: formattedPhone,
        shouldCreateUser: false,
      );

      if (!mounted) return;

      Navigator.pushNamed(
        context,
        AppRoutes.otp,
        arguments: OtpVerifyArgs(phone: formattedPhone, isSignUp: false),
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      final isUnknownAccount =
          e.code == 'user_not_found' ||
          (e.code == 'otp_disabled' &&
              e.message.toLowerCase().contains('signups not allowed for otp'));

      if (isUnknownAccount) {
        setState(() => _accountNotFound = true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send OTP: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign In')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Welcome Back',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Enter your registered +60 mobile number to receive a 6-digit login code.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) {
                    if (_accountNotFound) {
                      setState(() => _accountNotFound = false);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Phone Number *',
                    prefixText: '+60 ',
                    hintText: '12-345 6789',
                    prefixIcon: Icon(Icons.phone_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: _authService.validateMalaysianPhone,
                ),
                if (_accountNotFound) ...[
                  const SizedBox(height: 16),
                  Text(
                    'No account was found for this phone number. Please sign up first.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pushNamed(context, AppRoutes.signUp);
                    },
                    child: const Text('Sign up'),
                  ),
                ],
                const SizedBox(height: 28),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed: _isLoading ? null : _handleSignIn,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Send Verification Code'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
