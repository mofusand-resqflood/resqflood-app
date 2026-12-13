import 'dart:async';

/// Fences cache/biometric writes across logout and account changes.
class SessionWork {
  SessionWork._();

  static int _generation = 0;
  static int _logoutGeneration = 0;
  static bool _frozen = false;
  static bool _configured = false;
  static String? _userId;
  static final Set<Future<void>> _writes = {};

  static int get generation => _generation;
  static int get logoutGeneration => _logoutGeneration;
  static bool get frozen => _frozen;

  static bool allows(int generation, {String? userId}) {
    if (_frozen || generation != _generation) return false;
    if (!_configured) return true;
    return _userId != null && (userId == null || userId == _userId);
  }

  static void setUser(String? userId) {
    if (!_configured || userId != _userId) {
      _generation++;
      _configured = true;
      _userId = userId;
    }
  }

  static void freeze() {
    _frozen = true;
    _generation++;
    _logoutGeneration++;
  }

  static void release(String? userId) {
    _generation++;
    _userId = userId;
    _configured = true;
    _frozen = false;
  }

  static Future<bool> write(
    int generation,
    Future<void> Function() action, {
    String? userId,
  }) async {
    if (!allows(generation, userId: userId)) return false;

    final finished = Completer<void>();
    _writes.add(finished.future);

    try {
      await action();
      return true;
    } finally {
      _writes.remove(finished.future);
      finished.complete();
    }
  }

  static Future<void> drain() async {
    await Future.wait(List<Future<void>>.of(_writes));
  }
}
