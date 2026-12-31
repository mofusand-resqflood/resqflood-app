// RQF-341: a request that gets no answer fails instead of loading forever.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:resqflood_app/services/time_limits.dart';

void main() {
  test('a silent server fails after the limit', () async {
    final client = TimeLimitClient(
      inner: MockClient((_) => Completer<http.Response>().future),
      limit: const Duration(milliseconds: 50),
    );
    await expectLater(
      client.get(Uri.parse('https://example.test')),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('an answer in time is passed on', () async {
    final client = TimeLimitClient(
      inner: MockClient((_) async => http.Response('ok', 200)),
    );
    final response = await client.get(Uri.parse('https://example.test'));
    expect(response.body, 'ok');
  });

  test('database requests have a limit and one retry', () {
    expect(databaseOptions.requestTimeout, databaseTimeLimit);
    expect(databaseOptions.retryCount, 1);
  });
}
