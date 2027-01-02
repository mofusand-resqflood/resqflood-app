import 'dart:async';
import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'biometric_service.dart';
import 'location_broadcast_service.dart';
import 'responder_case_cache.dart';
import 'secure_session_storage.dart';
import 'session_work.dart';
import 'sync_service.dart';

class SessionService extends ChangeNotifier {
  SessionService._();

  static final SessionService instance = SessionService._();

  SessionService.forTesting({
    required SecureSessionStorage storage,
    required Future<void> Function() signOutSession,
    required bool Function() hasSession,
    required Future<void> Function() pauseSync,
    required Future<void> Function() removeChannels,
  }) {
    _storage = storage;
    _signOutSession = signOutSession;
    _hasSession = hasSession;
    _pauseSync = pauseSync;
    _removeChannels = removeChannels;
  }

  SecureSessionStorage? _storage;
  late Future<void> Function() _signOutSession;
  late bool Function() _hasSession;
  late Future<void> Function() _pauseSync;
  late Future<void> Function() _removeChannels;

  StreamSubscription<AuthState>? _subscription;
  Future<void>? _operation;

  bool _blocking = false;
  String? _error;
  String? _observedUser;
  int _navigationEpoch = 0;
  bool _clearImageCache = false;

  bool get isConfigured => _storage != null;
  bool get blocking => _blocking;
  String? get error => _error;
  int get navigationEpoch => _navigationEpoch;

  /// Complete interrupted cleanup before Supabase can restore credentials.
  static Future<void> prepareStartup(SecureSessionStorage storage) async {
    await storage.initialize();
    if (!storage.logoutPending) return;

    SessionWork.freeze();
    await SessionWork.drain();
    await storage.clearCredentials();
    await clearAccountCaches();
    await storage.finishLogout();
    SessionWork.release(null);
  }

  void configure(SupabaseClient client, SecureSessionStorage storage) {
    if (isConfigured) {
      throw StateError('SessionService is already configured.');
    }

    _storage = storage;
    _signOutSession = () => client.auth
        .signOut(scope: SignOutScope.local)
        .timeout(const Duration(seconds: 10));
    _hasSession = () => client.auth.currentSession != null;
    _pauseSync = SyncService.instance.pauseForLogout;
    _removeChannels = () async {
      await client.removeAllChannels();
    };
    _clearImageCache = true;

    _observedUser = client.auth.currentUser?.id;
    SessionWork.setUser(_observedUser);

    storage.isCurrentSession = (raw) {
      final current = client.auth.currentSession;
      if (current == null) return false;

      final decoded = jsonDecode(raw);
      return decoded is Map &&
          decoded['access_token'] == current.accessToken;
    };

    _subscription = client.auth.onAuthStateChange.listen((state) {
      final previous = _observedUser;
      final next = state.session?.user.id;
      _observedUser = next;

      if (_blocking) return;

      if (previous != null && next != previous) {
        // Also catches older callers signing out or silently switching users.
        unawaited(signOut().catchError((Object _) {}));
        return;
      }

      SessionWork.setUser(next);

      if (state.event == AuthChangeEvent.tokenRefreshed &&
          state.session != null) {
        unawaited(
          BiometricService()
              .syncRefreshedSession(state.session!)
              .catchError((Object _) {}),
        );
      }
    }, onError: (Object _, StackTrace __) {});
  }

  Future<void> signOut() {
    if (!isConfigured) {
      throw StateError('SessionService has not been initialized.');
    }

    final active = _operation;
    if (active != null) return active;

    final run = _runSignOut();
    _operation = run;

    return run.whenComplete(() {
      if (identical(_operation, run)) _operation = null;
    });
  }

  Future<void> _runSignOut() async {
    _blocking = true;
    _error = null;
    _navigationEpoch++;

    SessionWork.freeze();
    LocationBroadcastService.stopAllForLogout();
    notifyListeners();

    try {
      await _storage!.beginLogout();
      await _pauseSync();
      await SessionWork.drain();

      try {
        await _signOutSession();
      } catch (_) {
        // The SDK can clear local auth before a remote request fails.
        if (_hasSession()) rethrow;
      }

      if (_hasSession()) {
        throw StateError('Local auth session is still present.');
      }

      await _removeChannels();
      await _storage!.clearCredentials();
      await clearAccountCaches();

      if (_clearImageCache) {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      }

      await _storage!.finishLogout();
      _observedUser = null;
      SessionWork.release(null);

      _blocking = false;
      _navigationEpoch++;
      notifyListeners();
    } catch (_) {
      _error =
          'Sign-out cleanup could not finish. Retry before using another account.';
      notifyListeners();
      rethrow;
    }
  }

  static bool isAccountCacheKey(String key) =>
      key.startsWith('auth_role_') ||
      key.startsWith('rqf307.active_request.') ||
      key.startsWith('rqf.cases.') ||
      key.startsWith('rqf.responder.') ||
      key.startsWith('rqf.shelter.') ||
      key.startsWith('resident_last_') ||
      key.startsWith('rqf321.resident_shelter_qr.') ||
      key == 'cached_open_shelters' ||
      key == 'cached_rescue_cases' ||
      key == 'cached_latest_announcement';

  static Future<void> clearAccountCaches() async {
    await ResponderCaseCache.clearAll();

    final preferences = await SharedPreferences.getInstance();
    for (final key
        in preferences.getKeys().where(isAccountCacheKey).toList()) {
      if (!await preferences.remove(key)) {
        throw StateError('Account cache cleanup failed.');
      }
    }

    // Do not delete resqflood.db/offline_queue. It contains unsent resident
    // requests, not disposable responder case snapshots.
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
 