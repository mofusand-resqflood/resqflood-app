// ResQFlood | All roles | Time limits (RQF-341)
//
// Nothing that waits for the network or the GPS may load forever. When a limit
// is reached the request fails, so the screen shows its normal error, saved
// copy or offline queue.
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// One database request. A read is tried twice before it fails.
const Duration databaseTimeLimit = Duration(seconds: 15);

/// Every other server call: sign in, functions (also the AI ones) and uploads.
const Duration serverTimeLimit = Duration(seconds: 60);

/// Waiting for the GPS position.
const Duration locationTimeLimit = Duration(seconds: 10);

const PostgrestClientOptions databaseOptions = PostgrestClientOptions(
  requestTimeout: databaseTimeLimit,
  retryCount: 1,
);

/// The HTTP client for Supabase. Fails a request that gets no answer in time.
class TimeLimitClient extends http.BaseClient {
  TimeLimitClient({http.Client? inner, this.limit = serverTimeLimit})
    : _inner = inner ?? http.Client();

  final http.Client _inner;
  final Duration limit;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request).timeout(limit);

  @override
  void close() => _inner.close();
}
