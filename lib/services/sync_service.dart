import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_database.dart';
import 'offline_queue_service.dart';
import 'sos_service.dart';

class SyncService extends ChangeNotifier {
  SyncService._();

  static final SyncService instance = SyncService._();

  Timer? _timer;
  StreamSubscription<AuthState>? _authSubscription;

  bool _running = false;
  String? lastError;

  bool get isRunning => _running;

  void start() {
    if (_timer != null) return;

    _timer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(sync()),
    );

    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      _,
    ) {
      unawaited(sync());
    });

    unawaited(sync());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;

    unawaited(_authSubscription?.cancel());
    _authSubscription = null;
  }

  Future<void> sync() async {
    if (_running) {
      return;
    }

    final actor = Supabase.instance.client.auth.currentUser?.id;

    if (actor == null) {
      return;
    }

    _running = true;
    lastError = null;
    notifyListeners();

    try {
      final rows = await LocalDatabase.instance.readQueued();

      for (final row in rows) {
        if (Supabase.instance.client.auth.currentUser?.id != actor) {
          break;
        }

        if (row['request_type'] != 'sos_v2') {
          continue;
        }

        try {
          final envelope = Map<String, dynamic>.from(
            jsonDecode(row['payload'] as String) as Map,
          );

          if (envelope['actor_id'] != actor) {
            continue;
          }
          await SosService.instance.transmit(envelope);

          await LocalDatabase.instance.removeQueued(row['id'] as int);
        } catch (error) {
          lastError =
              'Some requests are still saved locally without a confirmed '
              'receipt. Retry when connected. Persistent failures require '
              'support review.';
        }
      }
    } catch (error) {
      lastError = 'Unable to read or replay the local queue.';
    } finally {
      try {
        await OfflineQueueService.instance.refreshQueueCount();
      } catch (error) {
        lastError ??= 'Unable to refresh the local queue count.';
      }

      _running = false;
      notifyListeners();
    }
  }
}
