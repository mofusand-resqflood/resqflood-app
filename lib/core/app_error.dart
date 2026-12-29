// ResQFlood | All roles | One wording for errors (RQF-450)
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AppErrorKind { timeout, offline, permission, capacity, other }

/// An error in words that a user understands.
class AppError implements Exception {
  const AppError(this.kind, this.message);

  final AppErrorKind kind;
  final String message;

  static const String timeoutMessage =
      'The server did not answer in time. Your signal may be weak. '
      'Please try again.';
  static const String offlineMessage =
      'There is no internet connection. Please try again when the signal is '
      'back.';
  static const String permissionMessage =
      'Your account is not allowed to do this. Sign in again, or ask your '
      'administrator.';

  /// Sorts any error into one of the kinds. [fallback] is shown when the
  /// error has no text that helps the user.
  factory AppError.from(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (error is AppError) return error;
    if (error is TimeoutException) {
      return const AppError(AppErrorKind.timeout, timeoutMessage);
    }
    if (error is PostgrestException) return _fromDatabase(error, fallback);
    if (error is StorageException) {
      final denied =
          error.statusCode == '401' ||
          error.statusCode == '403' ||
          error.message.toLowerCase().contains('row-level security');
      return denied
          ? const AppError(AppErrorKind.permission, permissionMessage)
          : AppError(AppErrorKind.other, fallback);
    }
    // This one is also an AuthException, so it is checked first.
    if (error is AuthRetryableFetchException || _isNoConnection(error)) {
      return const AppError(AppErrorKind.offline, offlineMessage);
    }
    if (error is AuthException) {
      return const AppError(AppErrorKind.permission, permissionMessage);
    }
    if (error.toString().toLowerCase().contains('timed out')) {
      return const AppError(AppErrorKind.timeout, timeoutMessage);
    }
    return AppError(AppErrorKind.other, fallback);
  }

  static AppError _fromDatabase(PostgrestException error, String fallback) {
    final code = error.code ?? '';
    final text = error.message.toLowerCase();

    // The database functions of this app write their own messages. They use
    // P0001, or 42501 when the account is not allowed.
    final ownMessage = code.isEmpty || code == 'P0001';

    if (text.contains('capacity would be exceeded') ||
        text.contains('currently full')) {
      return AppError(AppErrorKind.capacity, error.message);
    }
    if (text.contains('not authorised')) {
      return AppError(AppErrorKind.permission, error.message);
    }
    if (code == '42501' ||
        code == '401' ||
        code == '403' ||
        code.startsWith('PGRST30')) {
      return const AppError(AppErrorKind.permission, permissionMessage);
    }
    // 57014 = the database stopped a slow query. 504 = gateway timeout.
    if (code == '57014' || code == '504') {
      return const AppError(AppErrorKind.timeout, timeoutMessage);
    }
    return AppError(AppErrorKind.other, ownMessage ? error.message : fallback);
  }

  static bool _isNoConnection(Object error) {
    final type = error.runtimeType.toString().toLowerCase();
    final text = error.toString().toLowerCase();
    return type.contains('socket') ||
        type.contains('clientexception') ||
        text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('failed to fetch') ||
        text.contains('xmlhttprequest error');
  }

  /// The same error with a few words in front, for example
  /// "Check-in was not completed: ".
  AppError withPrefix(String prefix) => AppError(kind, '$prefix$message');

  String get title => switch (kind) {
    AppErrorKind.timeout => 'Connection timed out',
    AppErrorKind.offline => 'No internet connection',
    AppErrorKind.permission => 'Not allowed',
    AppErrorKind.capacity => 'Not enough places',
    AppErrorKind.other => 'Not completed',
  };

  IconData get icon => switch (kind) {
    AppErrorKind.timeout => Icons.timer_off_outlined,
    AppErrorKind.offline => Icons.wifi_off,
    AppErrorKind.permission => Icons.lock_outline,
    AppErrorKind.capacity => Icons.groups_outlined,
    AppErrorKind.other => Icons.error_outline,
  };

  @override
  String toString() => message;
}

/// The same error banner on every screen.
class AppErrorBanner extends StatelessWidget {
  const AppErrorBanner({super.key, required this.error});

  final AppError error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Semantics(
      liveRegion: true,
      child: Container(
        key: Key('error_banner_${error.kind.name}'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(error.icon, color: colors.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    error.title,
                    style: TextStyle(
                      color: colors.onErrorContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    error.message,
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
