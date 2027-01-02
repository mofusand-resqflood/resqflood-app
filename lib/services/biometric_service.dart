import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_work.dart';
import '../core/responder_roles.dart';

class SavedResponderSession {
  const SavedResponderSession({
    required this.userId,
    required this.refreshToken,
    required this.stationId,
    required this.memberId,
    this.fullName,
  });

  final String userId;
  final String refreshToken;
  final String stationId;
  final String memberId;
  final String? fullName;

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'refresh_token': refreshToken,
    'station_id': stationId,
    'member_id': memberId,
    'full_name': fullName,
  };

  factory SavedResponderSession.fromJson(Map<String, dynamic> json) =>
      SavedResponderSession(
        userId: json['user_id'] as String? ?? '',
        refreshToken: json['refresh_token'] as String? ?? '',
        stationId: json['station_id'] as String? ?? '',
        memberId: json['member_id'] as String? ?? '',
        fullName: json['full_name'] as String?,
      );
}

class BiometricService {
  BiometricService({
    LocalAuthentication? localAuth,
    FlutterSecureStorage? secureStorage,
    SupabaseClient? supabaseClient,
  }) : _localAuth = localAuth ?? LocalAuthentication(),
       _storage = secureStorage ?? const FlutterSecureStorage(),
       _supabase = supabaseClient;

  static const _enabledKey = 'responder_biometric_enabled';
  static const _sessionKey = 'responder_saved_session';

  final LocalAuthentication _localAuth;
  final FlutterSecureStorage _storage;
  final SupabaseClient? _supabase;

  SupabaseClient get _client => _supabase ?? Supabase.instance.client;

  Future<bool> isDeviceSupported() async {
    try {
      return await _localAuth.isDeviceSupported() &&
          await _localAuth.canCheckBiometrics &&
          (await _localAuth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _localAuth.getAvailableBiometrics();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> isBiometricEnabled() async {
    if (SessionWork.frozen) return false;

    try {
      return await _storage.read(key: _enabledKey) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> saveSession({
    required Session session,
    required String stationId,
    required String memberId,
    String? fullName,
  }) async {
    final generation = SessionWork.generation;
    final token = session.refreshToken;

    if (token == null || token.isEmpty) {
      throw StateError('No refresh token available.');
    }

    final saved = SavedResponderSession(
      userId: session.user.id,
      refreshToken: token,
      stationId: stationId,
      memberId: memberId,
      fullName: fullName,
    );

    await SessionWork.write(
      generation,
      () => _storage.write(
        key: _sessionKey,
        value: jsonEncode(saved.toJson()),
      ),
      userId: session.user.id,
    );
  }

  Future<SavedResponderSession?> readSavedSession() async {
    if (SessionWork.frozen) return null;

    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null || raw.isEmpty) return null;

      final saved = SavedResponderSession.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );

      return saved.userId.isEmpty || saved.refreshToken.isEmpty
          ? null
          : saved;
    } catch (_) {
      return null;
    }
  }

  Future<bool> setBiometricEnabled(
    bool enabled, {
    String? stationId,
    String? memberId,
    String? fullName,
  }) async {
    if (!enabled) {
      await clearBiometricData();
      return false;
    }

    final generation = SessionWork.generation;

    if (!await isDeviceSupported() ||
        !await authenticate(
          reason: 'Confirm your fingerprint or face to enable quick unlock',
        )) {
      return false;
    }

    if (!SessionWork.allows(generation)) return false;

    final session = _client.auth.currentSession;
    if (session == null) return false;

    final dynamic account = await _client.rpc('my_account_status');

    if (!SessionWork.allows(generation, userId: session.user.id) ||
        account is! Map ||
        account['id'] != session.user.id ||
        !isResponderRole(account['role']) ||
        account['is_active'] != true) {
      return false;
    }

    final meta = session.user.appMetadata;

    await saveSession(
      session: session,
      stationId: stationId ?? meta['station_id'] as String? ?? '',
      memberId: memberId ?? meta['member_id'] as String? ?? '',
      fullName:
          fullName ?? session.user.userMetadata?['full_name'] as String?,
    );

    return SessionWork.write(
      generation,
      () => _storage.write(key: _enabledKey, value: 'true'),
      userId: session.user.id,
    );
  }

  Future<void> syncRefreshedSession(Session session) async {
    final generation = SessionWork.generation;

    if (!await isBiometricEnabled()) return;
    final saved = await readSavedSession();

    if (saved == null ||
        saved.userId != session.user.id ||
        !SessionWork.allows(generation, userId: session.user.id) ||
        _client.auth.currentSession?.refreshToken != session.refreshToken) {
      return;
    }

    await saveSession(
      session: session,
      stationId: saved.stationId,
      memberId: saved.memberId,
      fullName: saved.fullName,
    );
  }

  Future<bool> canUnlockWithBiometrics() async =>
      await isBiometricEnabled() &&
      await readSavedSession() != null &&
      await isDeviceSupported();

  Future<bool> authenticate({
    String reason = 'Verify your identity to unlock ResQFlood Responder',
  }) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<Session?> unlockSavedSession() async {
    final logoutGeneration = SessionWork.logoutGeneration;
    final saved = await readSavedSession();

    if (saved == null ||
        !await isDeviceSupported() ||
        !await authenticate()) {
      return null;
    }

    if (SessionWork.frozen ||
        logoutGeneration != SessionWork.logoutGeneration) {
      return null;
    }

    try {
      final response = await _client.auth.setSession(saved.refreshToken);

      if (SessionWork.frozen ||
          logoutGeneration != SessionWork.logoutGeneration) {
        await _client.auth.signOut(scope: SignOutScope.local);
        return null;
      }

      final restored = response.session;

      if (restored == null || restored.user.id != saved.userId) {
        await _client.auth.signOut(scope: SignOutScope.local);
        return null;
      }

      await saveSession(
        session: restored,
        stationId: saved.stationId,
        memberId: saved.memberId,
        fullName: saved.fullName,
      );

      // The root AuthGate still decides role, approval, and active membership.
      return restored;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearBiometricData() async {
    await _storage.delete(key: _enabledKey);
    await _storage.delete(key: _sessionKey);
  }
}
