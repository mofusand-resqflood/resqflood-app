// ResQFlood | First Responder | Testing
//
// RQF-355: the app side of the PIN lockout (5 wrong PINs lock the account for
// 15 minutes). The counting itself happens in the member_login function and
// is tested in supabase/functions/member_login/member_login_test.ts.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:resqflood_app/services/member_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Fake HTTP layer standing in for the member_login Edge Function.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this._handler);

  final http.Response Function(int call) _handler;
  int calls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    final response = _handler(calls);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }
}

MemberAuthService _service(_FakeHttp fake) => MemberAuthService(
  client: SupabaseClient(
    'http://localhost:54321',
    'test-anon-key',
    httpClient: fake,
  ),
);

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status);

Future<MemberAuthException> _tryPin(MemberAuthService service) async {
  try {
    await service.signIn(stationId: 'stn-01', memberId: 'm-01', pin: '000000');
  } on MemberAuthException catch (error) {
    return error;
  }
  fail('Expected MemberAuthException');
}

void main() {
  group('RQF-355 PIN lockout (app side)', () {
    test(
      'wrong PINs count down the attempts left, then the 5th locks',
      () async {
        final lockedUntil = DateTime.now().toUtc().add(
          const Duration(minutes: 15),
        );
        final fake = _FakeHttp(
          (call) => call < 5
              ? _json(401, {
                  'error': 'invalid_credentials',
                  'message': 'Station ID, Member ID, or PIN is incorrect.',
                  'attempts_remaining': 5 - call,
                })
              : _json(423, {
                  'error': 'account_locked',
                  'message': 'Too many incorrect PIN attempts. Try again after 15 minutes.',
                  'locked_until': lockedUntil.toIso8601String(),
                }),
        );
        final service = _service(fake);

        final left = <int?>[];
        for (var attempt = 1; attempt <= 4; attempt++) {
          final error = await _tryPin(service);
          expect(error.failure, MemberAuthFailure.invalidCredentials);
          left.add(error.attemptsRemaining);
        }
        expect(left, [4, 3, 2, 1]);

        final fifth = await _tryPin(service);
        expect(fifth.failure, MemberAuthFailure.accountLocked);
        expect(fifth.message, contains('15 minutes'));
        expect(fifth.lockedUntil, isNotNull);
        final minutes = fifth.lockedUntil!.difference(DateTime.now().toUtc());
        expect(minutes.inMinutes, inInclusiveRange(13, 15));
      },
    );

    test('a locked reply without a body is still treated as locked', () async {
      final fake = _FakeHttp((_) => http.Response('', 423));
      final error = await _tryPin(_service(fake));

      expect(error.failure, MemberAuthFailure.accountLocked);
      expect(error.message, contains('15 minutes'));
      expect(error.lockedUntil, isNull);
    });

    test('a locked account never counts as a successful sign in', () async {
      final fake = _FakeHttp(
        (_) => _json(423, {
          'error': 'account_locked',
          'message': 'Too many incorrect PIN attempts.',
          'locked_until': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 15))
              .toIso8601String(),
          // A buggy server must not be able to slip a token in with a lock.
          'token_hash': 'should-be-ignored',
        }),
      );
      final service = _service(fake);

      final error = await _tryPin(service);

      expect(error.failure, MemberAuthFailure.accountLocked);
      expect(fake.calls, 1);
    });

    test('an unknown member and a wrong PIN give the same message', () async {
      final fake = _FakeHttp(
        (_) => _json(401, {
          'error': 'invalid_credentials',
          'message': 'Station ID, Member ID, or PIN is incorrect.',
        }),
      );
      final error = await _tryPin(_service(fake));

      expect(error.failure, MemberAuthFailure.invalidCredentials);
      // No attempt count is shown when the server does not send one, so an
      // unknown member cannot be told apart from a wrong PIN.
      expect(error.attemptsRemaining, isNull);
    });
  });
}
