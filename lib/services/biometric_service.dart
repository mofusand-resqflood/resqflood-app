import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  Map<String, dynamic> toJson() => <String, dynamic>{
    'user_id': userId,
    'refresh_token': refreshToken,
    'station_id': stationId,
    'member_id': memberId,
    'full_name': fullName,
  };

  factory SavedResponderSession.fromJson(Map<String, dynamic> json) {
    return SavedResponderSession(
      userId: json['user_id'] as String? ?? '',
      refreshToken: json['refresh_token'] as String? ?? '',
      stationId: json['station_id'] as String? ?? '',
      memberId: json['member_id'] as String? ?? '',
      fullName: json['full_name'] as String?,
    );
  }
}

class BiometricService {
  BiometricService({
    LocalAuthentication? localAuth,
    FlutterSecureStorage? secureStorage,
    SupabaseClient? supabaseClient,
  })  : _localAuth = localAuth ?? LocalAuthentication(),
        _storage = secureStorage ?? const FlutterSecureStorage(),
        _supabase = supabaseClient;

  static const String _enabledKey = 'responder_biometric_enabled';
  static const String _sessionKey = 'responder_saved_session';

  final LocalAuthentication _localAuth;
  final FlutterSecureStorage _storage;
  final SupabaseClient? _supabase;

  SupabaseClient get _client => _supabase ?? Supabase.instance.client;

  /// Returns true if the device has biometric hardware AND at least one
  /// enrolled fingerprint or face credential.
  Future<bool> isDeviceSupported() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      if (!supported) return false;

      final canCheck = await _localAuth.canCheckBiometrics;
      if (!canCheck) return false;

      final available = await _localAuth.getAvailableBiometrics();
      return available.isNotEmpty;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Returns the enrolled biometric types (e.g., fingerprint, face) so the UI
  /// can show an accurate icon and label.
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _localAuth.getAvailableBiometrics();
    } on PlatformException {
      return const <BiometricType>[];
    } catch (_) {
      return const <BiometricType>[];
    }
  }

  /// Reads whether the responder opted into biometric unlock.
  Future<bool> isBiometricEnabled() async {
    try {
      final raw = await _storage.read(key: _enabledKey);
      return raw == 'true';
    } catch (_) {
      return false;
    }
  }

  /// Saves the current responder Supabase session in FlutterSecureStorage
  /// so biometric unlock can restore it later.
  Future<void> saveSession({
    required Session session,
    required String stationId,
    required String memberId,
    String? fullName,
  }) async {
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      throw StateError('No refresh token available on the active session.');
    }

    final payload = SavedResponderSession(
      userId: session.user.id,
      refreshToken: refreshToken,
      stationId: stationId,
      memberId: memberId,
      fullName: fullName,
    );

    await _storage.write(
      key: _sessionKey,
      value: jsonEncode(payload.toJson()),
    );
  }

  /// Reads the saved responder session metadata from secure storage, if any.
  Future<SavedResponderSession?> readSavedSession() async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null || raw.isEmpty) return null;

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final saved = SavedResponderSession.fromJson(decoded);
      if (saved.userId.isEmpty || saved.refreshToken.isEmpty) {
        return null;
      }
      return saved;
    } catch (_) {
      return null;
    }
  }

  /// Enables or disables biometric unlock.
  /// When enabling, verifies device support and persists the active session.
  /// When disabling, clears the flag and removes the stored session token.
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

    final supported = await isDeviceSupported();
    if (!supported) {
      return false;
    }

    final authenticated = await authenticate(
      reason: 'Confirm your fingerprint or face to enable quick unlock',
    );
    if (!authenticated) {
      return false;
    }

    final currentSession = _client.auth.currentSession;
    if (currentSession != null) {
      final meta = currentSession.user.appMetadata;
      await saveSession(
        session: currentSession,
        stationId:
        stationId ?? (meta['station_id'] as String? ?? 'RESQ-STATION'),
        memberId: memberId ?? (meta['member_id'] as String? ?? 'RESPONDER'),
        fullName: fullName ??
            (currentSession.user.userMetadata?['full_name'] as String?),
      );
    }

    await _storage.write(key: _enabledKey, value: 'true');
    return true;
  }

  /// Updates the stored refresh token whenever Supabase rotates tokens.
  Future<void> syncRefreshedSession(Session session) async {
    final enabled = await isBiometricEnabled();
    if (!enabled) return;

    final existing = await readSavedSession();
    if (existing == null || existing.userId != session.user.id) return;

    await saveSession(
      session: session,
      stationId: existing.stationId,
      memberId: existing.memberId,
      fullName: existing.fullName,
    );
  }

  /// Returns true when biometric unlock is enabled, supported, and a saved
  /// responder session exists in secure storage.
  Future<bool> canUnlockWithBiometrics() async {
    final enabled = await isBiometricEnabled();
    if (!enabled) return false;

    final saved = await readSavedSession();
    if (saved == null) return false;

    return isDeviceSupported();
  }

  /// Prompts the OS biometric dialog (fingerprint / face).
  Future<bool> authenticate({
    String reason = 'Verify your identity to unlock ResQFlood Responder',
  }) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Prompts biometric authentication and, on success, restores the saved
  /// Supabase session via refresh token. Returns the restored [Session] or
  /// null if authentication failed or the session expired (requiring PIN).
  Future<Session?> unlockSavedSession() async {
    final saved = await readSavedSession();
    if (saved == null) return null;

    final supported = await isDeviceSupported();
    if (!supported) return null;

    final verified = await authenticate();
    if (!verified) return null;

    try {
      final response = await _client.auth.setSession(saved.refreshToken);
      final restored = response.session;
      if (restored != null) {
        await saveSession(
          session: restored,
          stationId: saved.stationId,
          memberId: saved.memberId,
          fullName: saved.fullName,
        );
      }
      return restored;
    } catch (_) {
      // Token expired or revoked (e.g., admin deactivated member) -> fall back to PIN.
      return null;
    }
  }

  /// Clears biometric preference and any stored session tokens.
  Future<void> clearBiometricData() async {
    try {
      await _storage.delete(key: _enabledKey);
      await _storage.delete(key: _sessionKey);
    } catch (_) {
      // Ignore storage errors on sign-out.
    }
  }
}