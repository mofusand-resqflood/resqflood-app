// ResQFlood | First Responder | Push Notifications

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Registers this device for responder push notifications and exposes
/// notification-tap events to the app's navigation layer.
class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  final StreamController<RemoteMessage> _notificationTaps =
      StreamController<RemoteMessage>.broadcast();

  StreamSubscription<RemoteMessage>? _openedAppSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  StreamSubscription<AuthState>? _authSubscription;

  RemoteMessage? _initialMessage;
  bool _initialized = false;
  bool _notificationsAllowed = false;

  Stream<RemoteMessage> get notificationTaps => _notificationTaps.stream;

  /// Initializes Firebase on Android/iOS. Desktop builds remain unaffected.
  Future<void> initialize() async {
    if (_initialized || !_isMobile) return;

    try {
      await Firebase.initializeApp();
      _initialized = true;

      final messaging = FirebaseMessaging.instance;

      _openedAppSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
        _notificationTaps.add,
      );

      _initialMessage = await messaging.getInitialMessage();

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      _notificationsAllowed =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      if (_notificationsAllowed) {
        await _registerCurrentToken();

        _tokenRefreshSubscription = messaging.onTokenRefresh.listen((token) {
          unawaited(_saveToken(token));
        });
      }

      // A user may sign in after app startup. Register their token then.
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange
          .listen((state) {
            if (state.session != null && _notificationsAllowed) {
              unawaited(_registerCurrentToken());
            }
          });

      // Also cover an already authenticated session.
      if (Supabase.instance.client.auth.currentSession != null &&
          _notificationsAllowed) {
        await _registerCurrentToken();
      }
    } catch (error, stackTrace) {
      debugPrint('Push notification initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Returns the notification that launched a terminated app, once only.
  RemoteMessage? takeInitialMessage() {
    final message = _initialMessage;
    _initialMessage = null;
    return message;
  }

  Future<void> _registerCurrentToken() async {
    if (!_initialized || !_notificationsAllowed) return;

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveToken(token);
      }
    } catch (error) {
      debugPrint('Could not register FCM device token: $error');
    }
  }

  Future<void> _saveToken(String token) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    try {
      final profile = await client
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();

      const responderRoles = {
        'first_responder',
        'field_responder',
        'dispatcher',
        'team_lead',
      };

      if (!responderRoles.contains(profile?['role'])) return;

      final platform = defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios'
          : 'android';

      await client.from('responder_device_tokens').upsert({
        'user_id': user.id,
        'device_token': token,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,device_token');
    } catch (error) {
      debugPrint('Could not save FCM device token: $error');
    }
  }

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> dispose() async {
    await _openedAppSubscription?.cancel();
    await _tokenRefreshSubscription?.cancel();
    await _authSubscription?.cancel();
    await _notificationTaps.close();
  }
}
