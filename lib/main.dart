import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_routes.dart';
import 'core/auth_gate.dart';
import 'core/theme.dart';
import 'l10n/app_localizations.dart';
import 'services/secure_session_storage.dart';
import 'services/session_service.dart';
import 'services/settings_service.dart';
import 'services/sync_service.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

// App language. Owned by SettingsService so the profile language selector
// (RQF-333) can change it and store it on the device.
final ValueNotifier<Locale> appLocale = SettingsService.instance.locale;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialise SQLite for desktop platforms before accessing the offline queue.
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  try {
    final uri = Uri.tryParse(_supabaseUrl);
    if (uri == null || uri.host.isEmpty || _supabaseAnonKey.isEmpty) {
      throw StateError('Missing Supabase configuration.');
    }

    final storage = SecureSessionStorage(
      legacySessionKey: 'sb-${uri.host.split('.').first}-auth-token',
    );

    await SessionService.prepareStartup(storage);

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

    SessionService.instance.configure(Supabase.instance.client, storage);
    await SyncService.instance.start();
    await SettingsService.instance.load();

    runApp(const ResQFloodApp());
  } catch (error, stackTrace) {
    debugPrint("RESQFLOOD STARTUP ERROR: $error");
    debugPrintStack(stackTrace: stackTrace);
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

class ResQFloodApp extends StatelessWidget {
  const ResQFloodApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: SessionService.instance,
    builder: (context, _) => ValueListenableBuilder<Locale>(
      valueListenable: appLocale,
      builder: (context, locale, _) => MaterialApp(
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
          if (!service.blocking) return child!;

          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: service.error == null
                    ? const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 16),
                          Text('Signing out and clearing local account data…'),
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
                              } catch (error, stackTrace) {
                                debugPrint('Retry cleanup failed: $error');
                                debugPrintStack(stackTrace: stackTrace);
                              }
                            },
                            child: const Text('Retry cleanup'),
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    ),
  );
}