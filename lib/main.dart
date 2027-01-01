import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'core/app_routes.dart';
import 'core/auth_gate.dart';
import 'core/theme.dart';
import 'l10n/app_localizations.dart';
import 'services/secure_session_storage.dart';
import 'services/session_service.dart';
import 'services/push_notification_service.dart';
import 'services/settings_service.dart';
import 'services/sync_service.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

// App language. Owned by SettingsService so the profile language selector
// (RQF-333) can change it and store it on the device.
final ValueNotifier<Locale> appLocale = SettingsService.instance.locale;

// Stable navigator key for notification-tap navigation.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  debugPrint('STARTUP 0: Initializing database...');
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    debugPrint('STARTUP: Desktop SQLite FFI initialized.');
  }

  try {
    debugPrint('STARTUP 1: Checking Supabase configuration...');

    final uri = Uri.tryParse(_supabaseUrl);
    if (uri == null || uri.host.isEmpty || _supabaseAnonKey.isEmpty) {
      throw StateError('Missing Supabase configuration.');
    }

    debugPrint('STARTUP 2: Creating secure session storage...');

    final storage = SecureSessionStorage(
      legacySessionKey: 'sb-${uri.host.split('.').first}-auth-token',
    );

    debugPrint('STARTUP 3: Preparing secure session storage...');
    await SessionService.prepareStartup(storage);
    debugPrint('STARTUP 3: Secure session storage prepared.');

    debugPrint('STARTUP 4: Initialising Supabase...');
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(
        autoRefreshToken: true,
        persistSession: true,
        localStorage: storage,
        detectSessionInUri: false,
      ),
    );
    debugPrint('STARTUP 4: Supabase initialised.');

    debugPrint('STARTUP 5: Configuring session service...');
    SessionService.instance.configure(Supabase.instance.client, storage);
    debugPrint('STARTUP 5: Session service configured.');

    debugPrint('STARTUP 6: Starting sync service...');
    await SyncService.instance.start();
    debugPrint('STARTUP 6: Sync service started.');

    debugPrint('STARTUP 7: Loading settings...');
    await SettingsService.instance.load();
    debugPrint('STARTUP 7: Settings loaded.');

    debugPrint('STARTUP 8: Launching ResQFlood...');
    runApp(const ResQFloodApp());
    unawaited(_startPushNotifications());
  } catch (error, stackTrace) {
    debugPrint('');
    debugPrint('========== RESQFLOOD STARTUP FAILURE ==========');
    debugPrint('ERROR TYPE: ${error.runtimeType}');
    debugPrint('ERROR: $error');
    debugPrint('STACK TRACE:');
    debugPrintStack(stackTrace: stackTrace);
    debugPrint('===============================================');

    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Secure startup could not finish. Check the app configuration and '
                'device storage, then close and reopen ResQFlood. '
                'Do not clear app data if you have unsent SOS requests.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _startPushNotifications() async {
  final service = PushNotificationService.instance;

  service.notificationTaps.listen(_handlePushNotificationTap);
  await service.initialize();

  final initialMessage = service.takeInitialMessage();
  if (initialMessage != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handlePushNotificationTap(initialMessage);
    });
  }
}

void _handlePushNotificationTap(RemoteMessage message) {
  // Requests is the safe destination until request-to-case ID mapping
  // is confirmed. Do not treat request_id as a cases.id.
  rootNavigatorKey.currentState?.pushNamed(AppRoutes.responderRequests);
}

class ResQFloodApp extends StatelessWidget {
  const ResQFloodApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: SessionService.instance,
    builder: (context, _) => ValueListenableBuilder<Locale>(
      valueListenable: appLocale,
      builder: (context, locale, _) => MaterialApp(
        navigatorKey: rootNavigatorKey,
        key: ValueKey(SessionService.instance.navigationEpoch),
        title: 'ResQFlood',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('ms')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AuthGate(),
        routes: AppRoutes.routes,
        builder: (context, child) {
          final service = SessionService.instance;
          if (!service.blocking) return _withLargeText(child!);

          return _withLargeText(
            Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: service.error == null
                      ? const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text(
                              'Signing out and clearing local account data…',
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(service.error!, textAlign: TextAlign.center),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: () async {
                                try {
                                  await service.signOut();
                                } catch (_) {}
                              },
                              child: const Text('Retry cleanup'),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  /// Large Text (RQF-335): scales the text of every screen. When the setting
  /// is off, the phone's own text size setting is left alone.
  static Widget _withLargeText(Widget child) => ValueListenableBuilder<bool>(
    valueListenable: SettingsService.instance.largeTextEnabled,
    builder: (context, largeText, _) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: SettingsService.textScalerFor(
          MediaQuery.textScalerOf(context),
          largeText: largeText,
        ),
      ),
      child: child,
    ),
  );
}
