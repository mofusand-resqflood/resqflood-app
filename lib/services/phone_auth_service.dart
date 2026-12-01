import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_profile_creation_gate.dart';

class PhoneAuthService {
  PhoneAuthService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _supabase => _clientOverride ?? Supabase.instance.client;

  /// Normalizes Malaysian mobile numbers into E.164 format (+60...)
  String formatMalaysianPhone(String rawInput) {
    var number = rawInput.replaceAll(RegExp(r'[\s\-()]'), '');

    if (number.startsWith('+60')) {
      number = number.substring(3);
    } else if (number.startsWith('60')) {
      number = number.substring(2);
    }

    if (number.startsWith('0')) {
      number = number.substring(1);
    }

    return '+60$number';
  }

  /// Validates Malaysian +60 mobile numbers.
  String? validateMalaysianPhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Phone number is required';
    }

    final cleaned = value.replaceAll(RegExp(r'[\s\-()]'), '');
    final normalized = cleaned.replaceFirst(RegExp(r'^\+?60'), '');

    if (!RegExp(r'^(?:0?1[02-9][0-9]{7}|0?11[0-9]{8})$').hasMatch(normalized)) {
      return 'Enter a valid +60 mobile number (e.g. 12-345 6789)';
    }

    return null;
  }

  /// Sends a 6-digit SMS OTP via Supabase Phone Auth.
  Future<void> sendOtp({
    required String phone,
    String? fullName,
    String? homeAddress,
    bool shouldCreateUser = true,
    String role = 'resident',
  }) async {
    final formattedPhone = formatMalaysianPhone(phone);

    final metadata = <String, dynamic>{
      if (role != 'resident') 'role': role,
      if (fullName != null) 'full_name': fullName.trim(),
      if (homeAddress != null) 'address': homeAddress.trim(),
    };

    try {
      await _supabase.auth.signInWithOtp(
        phone: formattedPhone,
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
    } on AuthException catch (e) {
      if (_looksLikeNetworkError(e.message)) {
        throw const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        );
      }
      rethrow;
    } catch (e) {
      if (_looksLikeNetworkError(e.toString())) {
        throw const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        );
      }
      rethrow;
    }
  }

  /// Verifies the OTP and ensures the appropriate profile/role is persisted.
  Future<AuthResponse> verifyOtp({
    required String phone,
    required String token,
    String? fullName,
    String? homeAddress,
    String role = 'resident',
  }) async {
    final formattedPhone = formatMalaysianPhone(phone);
    final isSignUp = fullName != null && homeAddress != null;
    final isShelterManager = role == 'shelter_manager';

    // Prevent AuthGate from querying before profile creation finishes.
    if (isSignUp || isShelterManager) {
      AuthProfileCreationGate.begin();
    }

    try {
      final response = await _supabase.auth.verifyOTP(
        type: OtpType.sms,
        phone: formattedPhone,
        token: token.trim(),
      );

      final user = response.user;

      if (user != null && isSignUp) {
        try {
          await _supabase.from('profiles').insert({
            'id': user.id,
            'full_name': fullName.trim(),
            'phone': formattedPhone,
            'address': homeAddress.trim(),
            'role': role,
          });

          AuthProfileCreationGate.notifyProfileCreated();
        } catch (error) {
          try {
            await _supabase.auth.signOut();
          } catch (_) {
            // Preserve the original profile insertion error.
          }

          throw ProfileSaveException();
        }
      } else if (user != null && isShelterManager) {
        try {
          final existing = await _supabase
              .from('profiles')
              .select('id, role')
              .eq('id', user.id)
              .maybeSingle();

          if (existing == null) {
            await _supabase.from('profiles').insert({
              'id': user.id,
              'phone': formattedPhone,
              'role': 'shelter_manager',
            });
          } else if (existing['role'] != 'shelter_manager') {
            await _supabase
                .from('profiles')
                .update({'role': 'shelter_manager'})
                .eq('id', user.id);
          }

          AuthProfileCreationGate.notifyProfileCreated();
        } catch (_) {
          // If profiles table is protected by RLS for pre-seeded accounts,
          // AuthGate will still read the existing shelter_manager profile.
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
    } on AuthException catch (e) {
      throw PhoneAuthFailure(mapVerifyErrorMessage(e));
    } catch (e) {
      if (_looksLikeNetworkError(e.toString())) {
        throw const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        );
      }
      rethrow;
    } finally {
      if (isSignUp || isShelterManager) {
        AuthProfileCreationGate.complete();
      }
    }
  }

  /// Maps Supabase OTP verification errors to clear user-facing copy.
  String mapVerifyErrorMessage(AuthException error) {
    final msg = error.message.toLowerCase();
    final code = (error.code ?? '').toLowerCase();

    if (_looksLikeNetworkError(msg)) {
      return 'No internet connection. Check your network and try again.';
    }
    if (code == 'otp_expired' || msg.contains('expired')) {
      return 'This verification code has expired. Tap Resend OTP for a new 6-digit code.';
    }
    if (code == 'otp_disabled' ||
        msg.contains('invalid') ||
        msg.contains('token') ||
        msg.contains('incorrect') ||
        msg.contains('wrong')) {
      return 'Invalid 6-digit code. Please check the SMS and try again.';
    }
    return error.message;
  }

  bool _looksLikeNetworkError(String message) {
    final lower = message.toLowerCase();
    return lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('clientexception') ||
        lower.contains('timed out');
  }

  Future<void> signOut() async {
    await _supabase.auth.signOut();
  }
}

class ProfileSaveException implements Exception {}

class PhoneAuthFailure implements Exception {
  const PhoneAuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}