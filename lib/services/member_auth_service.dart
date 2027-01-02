import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_work.dart';

enum MemberAuthFailure {
  invalidCredentials,
  accountLocked,
  accountDeactivated,
  network,
  unavailable,
}

class MemberAuthException implements Exception {
  const MemberAuthException({
    required this.failure,
    required this.message,
    this.attemptsRemaining,
    this.lockedUntil,
  });

  final MemberAuthFailure failure;
  final String message;
  final int? attemptsRemaining;
  final DateTime? lockedUntil;

  @override
  String toString() => message;
}

class MemberAuthService {
  MemberAuthService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static final RegExp _pinPattern = RegExp(r'^\d{6}$');

  /// Authenticates a pre-provisioned responder.
  ///
  /// The PIN is verified by the member_login Edge Function.
  /// No public account registration or client-side PIN verification occurs.
  ///
  /// A successful response is exchanged for a real Supabase Auth session.
  Future<AuthResponse> signIn({
    required String stationId,
    required String memberId,
    required String pin,
  }) async {
    final normalizedStation = stationId.trim().toUpperCase();
    final normalizedMember = memberId.trim().toUpperCase();
    final normalizedPin = pin.trim();

    if (normalizedStation.isEmpty ||
        normalizedMember.isEmpty ||
        !_pinPattern.hasMatch(normalizedPin)) {
      throw const MemberAuthException(
        failure: MemberAuthFailure.invalidCredentials,
        message: 'Enter your Station ID, Member ID and six-digit PIN.',
      );
    }

    if (SessionWork.frozen) {
      throw const MemberAuthException(
        failure: MemberAuthFailure.unavailable,
        message: 'Session cleanup is in progress. Please try again.',
      );
    }

    final logoutGeneration = SessionWork.logoutGeneration;

    try {
      final response = await _client.functions.invoke(
        'member_login',
        body: {
          'station_id': normalizedStation,
          'member_id': normalizedMember,
          'pin': normalizedPin,
        },
      );

      if (response.data is! Map) {
        throw const MemberAuthException(
          failure: MemberAuthFailure.unavailable,
          message: 'The login service returned an invalid response.',
        );
      }

      final data = Map<String, dynamic>.from(response.data as Map);

      if (data['success'] != true) {
        throw _exceptionFromPayload(data);
      }

      final tokenHash = data['token_hash'];

      if (tokenHash is! String || tokenHash.isEmpty) {
        throw const MemberAuthException(
          failure: MemberAuthFailure.unavailable,
          message: 'The login service did not return a valid session token.',
        );
      }

      // Do not establish a new session if logout started while the
      // login request was in progress.
      if (SessionWork.frozen ||
          logoutGeneration != SessionWork.logoutGeneration) {
        throw const MemberAuthException(
          failure: MemberAuthFailure.unavailable,
          message: 'Your session changed. Please try signing in again.',
        );
      }

      final authResponse = await _client.auth.verifyOTP(
        type: OtpType.magiclink,
        tokenHash: tokenHash,
      );

      if (authResponse.session == null || authResponse.user == null) {
        throw const MemberAuthException(
          failure: MemberAuthFailure.unavailable,
          message: 'Authentication did not return a valid session.',
        );
      }

      // Protect against logout beginning during token exchange.
      if (SessionWork.frozen ||
          logoutGeneration != SessionWork.logoutGeneration) {
        if (_client.auth.currentUser?.id == authResponse.user!.id) {
          await _client.auth.signOut(scope: SignOutScope.local);
        }

        throw const MemberAuthException(
          failure: MemberAuthFailure.unavailable,
          message: 'Your session changed. Please sign in again.',
        );
      }

      return authResponse;
    } on MemberAuthException {
      rethrow;
    } on FunctionsFetchException {
      // The request never reached the server (no internet, timeout).
      throw const MemberAuthException(
        failure: MemberAuthFailure.network,
        message: 'Unable to connect. Check your internet connection.',
      );
    } on FunctionException catch (error) {
      throw _exceptionFromFunctionError(error);
    } on AuthException {
      throw const MemberAuthException(
        failure: MemberAuthFailure.unavailable,
        message: 'Could not complete authentication. Please try again.',
      );
    } catch (_) {
      throw const MemberAuthException(
        failure: MemberAuthFailure.network,
        message: 'Unable to connect. Check your internet connection.',
      );
    }
  }

  MemberAuthException _exceptionFromFunctionError(
    FunctionException error,
  ) {
    final details = _toMap(error.details);

    final code = details['error']?.toString() ?? '';
    final message = details['message']?.toString();

    switch (code) {
      case 'invalid_credentials':
        return MemberAuthException(
          failure: MemberAuthFailure.invalidCredentials,
          message: message ??
              'Station ID, Member ID or PIN is incorrect.',
          attemptsRemaining: _toInt(details['attempts_remaining']),
        );

      case 'account_locked':
        return MemberAuthException(
          failure: MemberAuthFailure.accountLocked,
          message: message ??
              'Your account is locked. Try again after 15 minutes.',
          lockedUntil: DateTime.tryParse(
            details['locked_until']?.toString() ?? '',
          ),
        );

      case 'account_deactivated':
        return MemberAuthException(
          failure: MemberAuthFailure.accountDeactivated,
          message: message ??
              'Your responder account is deactivated. Contact an administrator.',
        );

      default:
        if (error.status == 401) {
          return const MemberAuthException(
            failure: MemberAuthFailure.invalidCredentials,
            message: 'Station ID, Member ID or PIN is incorrect.',
          );
        }

        if (error.status == 403) {
          return const MemberAuthException(
            failure: MemberAuthFailure.accountDeactivated,
            message: 'Your account is deactivated. Contact an administrator.',
          );
        }

        if (error.status == 423) {
          return const MemberAuthException(
            failure: MemberAuthFailure.accountLocked,
            message: 'Your account is locked. Try again after 15 minutes.',
          );
        }

        return const MemberAuthException(
          failure: MemberAuthFailure.unavailable,
          message: 'Responder login is temporarily unavailable.',
        );
    }
  }

  MemberAuthException _exceptionFromPayload(
    Map<String, dynamic> data,
  ) {
    final code = data['error']?.toString() ?? '';
    final message = data['message']?.toString();

    switch (code) {
      case 'invalid_credentials':
        return MemberAuthException(
          failure: MemberAuthFailure.invalidCredentials,
          message: message ?? 'Your login details are incorrect.',
          attemptsRemaining: _toInt(data['attempts_remaining']),
        );

      case 'account_locked':
        return MemberAuthException(
          failure: MemberAuthFailure.accountLocked,
          message: message ?? 'Your account is locked for 15 minutes.',
          lockedUntil: DateTime.tryParse(
            data['locked_until']?.toString() ?? '',
          ),
        );

      case 'account_deactivated':
        return MemberAuthException(
          failure: MemberAuthFailure.accountDeactivated,
          message: message ?? 'Your responder account is deactivated.',
        );

      default:
        return MemberAuthException(
          failure: MemberAuthFailure.unavailable,
          message: message ?? 'Responder login is unavailable.',
        );
    }
  }

  Map<String, dynamic> _toMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }
}