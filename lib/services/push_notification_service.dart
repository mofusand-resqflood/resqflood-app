// ResQFlood | First Responder | Push Notifications

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_routes.dart';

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

  /// Where a tapped notification goes. A case ID is the same as its request
  /// ID. A panic alert goes to the home screen, which shows Live Alerts.
  static ({String route, String? caseId}) destinationFor(
    Map<String, dynamic> data,
  ) {
    if (data['type'] == 'panic_alert') {
      return (route: AppRoutes.responder, caseId: null);
    }
    final id = data['request_id'];
    if (id is String && id.isNotEmpty) {
      return (route: AppRoutes.responderCaseDetails, caseId: id);
    }
    return (route: AppRoutes.responderRequests, caseId: null);
  }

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
            if (state.event == AuthChangeEvent.signedOut) {
              // The next person on this phone must not get these alerts.
              unawaited(_forgetToken());
              return;
            }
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

  /// The database saves the token only for an approved responder, and takes
  /// it away from whoever used this phone before.
  Future<void> _saveToken(String token) async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;

    try {
      await client.rpc(
        'register_device_token',
        params: {
          'p_token': token,
          'p_platform': defaultTargetPlatform == TargetPlatform.iOS
              ? 'ios'
              : 'android',
        },
      );
    } catch (error) {
      debugPrint('Could not save FCM device token: $error');
    }
  }

  Future<void> _forgetToken() async {
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (error) {
      debugPrint('Could not delete FCM device token: $error');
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
