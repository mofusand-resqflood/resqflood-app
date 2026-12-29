// ResQFlood | All roles | One tap, one submission (RQF-450)
import 'dart:async';

import '../services/local_database.dart';

/// Joins repeated taps. While an action is running, a second call for the
/// same [run] name gets the answer of the first call and sends nothing.
class SubmitGuard {
  final Map<String, Future<Object?>> _running = {};

  Future<T> run<T>(String action, Future<T> Function() send) {
    final running = _running[action];
    if (running != null) return running.then((value) => value as T);

    final started = Future<T>.sync(send).whenComplete(() {
      _running.remove(action);
    });
    _running[action] = started;
    return started;
  }
}

/// Keeps one idempotency key (a random UUID) for each unfinished action.
///
/// A retry after a lost answer uses the same key, so the server returns its
/// first answer and does not save a second row.
class IdempotencyKeys {
  IdempotencyKeys({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// After this time a tap is a new action, not a retry.
  static const Duration maxAge = Duration(minutes: 5);

  final DateTime Function() _clock;
  final Map<String, ({String key, DateTime madeAt})> _keys = {};

  static String newKey() => LocalDatabase.generateFixedId();

  String keyFor(String action) {
    final saved = _keys[action];
    if (saved != null && _clock().difference(saved.madeAt) < maxAge) {
      return saved.key;
    }
    final key = newKey();
    _keys[action] = (key: key, madeAt: _clock());
    return key;
  }

  /// Hands the key over, for example to the offline queue.
  String take(String action) {
    final key = keyFor(action);
    _keys.remove(action);
    return key;
  }

  /// The action is finished. The next tap gets a new key.
  void finish(String action) => _keys.remove(action);
}
