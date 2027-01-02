import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class SessionSecrets {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<void> clear();
  Future<Map<String, String>> readAll();
}

class DeviceSessionSecrets implements SessionSecrets {
  const DeviceSessionSecrets();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> clear() => _storage.deleteAll();

  @override
  Future<Map<String, String>> readAll() => _storage.readAll();
}

/// Supabase owns token restoration/refresh. Only persistence is replaced.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({
    required this.legacySessionKey,
    SessionSecrets? secrets,
  }) : _secrets = secrets ?? const DeviceSessionSecrets();

  static const logoutPendingKey = 'rqf.logout.pending.v1';

  final String legacySessionKey;
  final SessionSecrets _secrets;

  String get sessionKey => 'rqf.secure.$legacySessionKey';

  late SharedPreferences _preferences;
  Future<void>? _initialization;
  Future<void> _tail = Future<void>.value();
  bool _blocked = false;

  bool Function(String serializedSession)? isCurrentSession;

  bool get logoutPending =>
      _preferences.getBool(logoutPendingKey) == true;

  Future<T> _serialized<T>(Future<T> Function() operation) async {
    final previous = _tail;
    final finished = Completer<void>();
    _tail = finished.future;

    await previous;
    try {
      return await operation();
    } finally {
      finished.complete();
    }
  }

  @override
  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    _preferences = await SharedPreferences.getInstance();
    _blocked = logoutPending;
    if (_blocked) return;

    final legacy = _preferences.getString(legacySessionKey);
    if (legacy != null) {
      if (await _secrets.read(sessionKey) == null) {
        await _secrets.write(sessionKey, legacy);
      }

      if (!await _preferences.remove(legacySessionKey)) {
        throw StateError('Could not remove the legacy session.');
      }
    }
  }

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() => _serialized(() async {
    if (_blocked || logoutPending) return null;
    return _secrets.read(sessionKey);
  });

  @override
  Future<void> persistSession(String persistSessionString) =>
      _serialized(() async {
        if (_blocked || logoutPending) return;
        if (isCurrentSession?.call(persistSessionString) == false) return;
        await _secrets.write(sessionKey, persistSessionString);
      });

  @override
  Future<void> removePersistedSession() =>
      _serialized(() => _secrets.delete(sessionKey));

  Future<void> beginLogout() async {
    _blocked = true;

    if (!await _preferences.setBool(logoutPendingKey, true)) {
      throw StateError('Could not record logout intent.');
    }

    await _tail;
  }

  Future<void> clearCredentials() => _serialized(() async {
    // This app currently uses secure storage only for auth/biometric data.
    await _secrets.clear();

    if ((await _secrets.readAll()).isNotEmpty) {
      throw StateError('Secure credential cleanup was not confirmed.');
    }

    for (final key in _preferences.getKeys().toList()) {
      if (key == legacySessionKey ||
          key == 'SUPABASE_PERSIST_SESSION_KEY' ||
          RegExp(r'^sb-.*-auth-token$').hasMatch(key)) {
        if (!await _preferences.remove(key)) {
          throw StateError('Legacy credential cleanup failed.');
        }
      }
    }
  });

  Future<void> finishLogout() async {
    if (!await _preferences.remove(logoutPendingKey)) {
      throw StateError('Could not finish logout cleanup.');
    }
    _blocked = false;
  }
}
