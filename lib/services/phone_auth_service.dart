import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_profile_creation_gate.dart';
import 'session_service.dart';
import 'session_work.dart';

class PhoneAuthService {
  PhoneAuthService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;

  SupabaseClient get _supabase =>
      _clientOverride ?? Supabase.instance.client;

  String formatMalaysianPhone(String rawInput) {
    var number = rawInput.replaceAll(RegExp(r'[\s\-()]'), '');

    if (number.startsWith('+60')) {
      number = number.substring(3);
    } else if (number.startsWith('60')) {
      number = number.substring(2);
    }

    if (number.startsWith('0')) number = number.substring(1);
    return '+60$number';
  }

  String? validateMalaysianPhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Phone number is required';
    }

    final cleaned = value.replaceAll(RegExp(r'[\s\-()]'), '');
    final normalized = cleaned.replaceFirst(RegExp(r'^\+?60'), '');

    if (!RegExp(r'^(?:0?1[02-9][0-9]{7}|0?11[0-9]{8})$')
        .hasMatch(normalized)) {
      return 'Enter a valid +60 mobile number (e.g. 12-345 6789)';
    }

    return null;
  }

  void _validateRole(String role) {
    if (role != 'resident' && role != 'shelter_manager') {
      throw const PhoneAuthFailure(
        'Responder accounts must be registered by an administrator.',
      );
    }
  }

  Future<void> sendOtp({
    required String phone,
    String? fullName,
    String? homeAddress,
    bool shouldCreateUser = true,
    String role = 'resident',
  }) async {
    _validateRole(role);

    final metadata = <String, dynamic>{
      if (fullName != null) 'full_name': fullName.trim(),
      if (homeAddress != null) 'address': homeAddress.trim(),
    };

    try {
      await _supabase.auth.signInWithOtp(
        phone: formatMalaysianPhone(phone),
        shouldCreateUser: shouldCreateUser,
        data: metadata.isEmpty ? null : metadata,
      );
    } on SocketException {
      throw const PhoneAuthFailure(
        'No internet connection. Check your network and try again.',
      );
    } on TimeoutException {
      throw const PhoneAuthFailure(
        'Network request timed out. Check your connection and try again.',
      );
    } catch (error) {
      if (_looksLikeNetworkError(error.toString())) {
        throw const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        );
      }
      rethrow;
    }
  }

  Future<AuthResponse> verifyOtp({
    required String phone,
    required String token,
    String? fullName,
    String? homeAddress,
    String role = 'resident',
  }) async {
    _validateRole(role);
    final logoutGeneration = SessionWork.logoutGeneration;

    final isSignUp = fullName != null && homeAddress != null;
    final manager = role == 'shelter_manager';
    final createsProfile = isSignUp || manager;

    if (createsProfile) AuthProfileCreationGate.begin();

    try {
      final response = await _supabase.auth.verifyOTP(
        type: OtpType.sms,
        phone: formatMalaysianPhone(phone),
        token: token.trim(),
      );

      if (SessionWork.frozen ||
          logoutGeneration != SessionWork.logoutGeneration) {
        await signOut();
        throw const PhoneAuthFailure(
          'Sign-in was cancelled. Please start again.',
        );
      }

      final user = response.user;

      if (user != null && createsProfile) {
        try {
          if (manager) {
            await _supabase.rpc('apply_shelter_manager');
          } else {
            await _supabase.from('profiles').insert({
              'id': user.id,
              'full_name': fullName!.trim(),
              'phone': formatMalaysianPhone(phone),
              'address': homeAddress!.trim(),
            });
            // Sign up needs the privacy box ticked, so record the consent.
            try {
              await _supabase.rpc('accept_privacy_notice');
            } catch (_) {
              // The account is created; consent can be recorded later.
            }
          }

          AuthProfileCreationGate.notifyProfileCreated();
        } catch (_) {
          try {
            await signOut();
          } catch (_) {}

          throw ProfileSaveException();
        }
      }

      return response;
    } on ProfileSaveException {
      rethrow;
    } on SocketException {
      throw const PhoneAuthFailure(
        'No internet connection. Check your network and try again.',
      );
    } on TimeoutException {
      throw const PhoneAuthFailure(
        'Network request timed out. Check your connection and try again.',
      );
    } on AuthException catch (error) {
      throw PhoneAuthFailure(mapVerifyErrorMessage(error));
    } catch (error) {
      if (_looksLikeNetworkError(error.toString())) {
        throw const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        );
      }
      rethrow;
    } finally {
      if (createsProfile) AuthProfileCreationGate.complete();
    }
  }

  String mapVerifyErrorMessage(AuthException error) {
    final message = error.message.toLowerCase();
    final code = (error.code ?? '').toLowerCase();

    if (_looksLikeNetworkError(message)) {
      return 'No internet connection. Check your network and try again.';
    }

    if (code == 'otp_expired' || message.contains('expired')) {
      return 'This verification code has expired. '
          'Tap Resend OTP for a new 6-digit code.';
    }

    if (code == 'otp_disabled' ||
        message.contains('invalid') ||
        message.contains('token') ||
        message.contains('incorrect') ||
        message.contains('wrong')) {
      return 'Invalid 6-digit code. Please check the SMS and try again.';
    }

    return error.message;
  }

  bool _looksLikeNetworkError(String message) {
    final text = message.toLowerCase();

    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('clientexception') ||
        text.contains('timed out');
  }

  Future<void> signOut() async {
    if (SessionService.instance.isConfigured) {
      await SessionService.instance.signOut();
    } else {
      // Standalone injected-client tests.
      await _supabase.auth.signOut(scope: SignOutScope.local);
    }
  }
}

class ProfileSaveException implements Exception {}

class PhoneAuthFailure implements Exception {
  const PhoneAuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}