import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:resqflood_app/services/member_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Fake HTTP layer so the member_login Edge Function can be tested
/// without a network.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this._handler);

  final Future<http.Response> Function(http.BaseRequest request) _handler;
  int calls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    final response = await _handler(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }
}

MemberAuthService _service(_FakeHttp fake) {
  final client = SupabaseClient(
    'http://localhost:54321',
    'test-anon-key',
    httpClient: fake,
  );
  return MemberAuthService(client: client);
}

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status);

Future<MemberAuthException> _signInError(MemberAuthService service) async {
  try {
    await service.signIn(stationId: 'st-01', memberId: 'm-01', pin: '123456');
  } on MemberAuthException catch (e) {
    return e;
  }
  fail('Expected MemberAuthException');
}

void main() {
  group('RQF-355 MemberAuthService', () {
    test(
      'rejects an empty station, member or a PIN that is not 6 digits',
      () async {
        final fake = _FakeHttp((_) async => _json(200, {}));
        final service = _service(fake);

        for (final pin in ['', '12345', '1234567', 'abcdef']) {
          await expectLater(
            service.signIn(stationId: 'ST-01', memberId: 'M-01', pin: pin),
            throwsA(
              isA<MemberAuthException>().having(
                (e) => e.failure,
                'failure',
                MemberAuthFailure.invalidCredentials,
              ),
            ),
          );
        }
        await expectLater(
          service.signIn(stationId: ' ', memberId: 'M-01', pin: '123456'),
          throwsA(isA<MemberAuthException>()),
        );
        expect(fake.calls, 0, reason: 'bad input must not reach the server');
      },
    );

    test('wrong PIN shows invalid credentials', () async {
      final fake = _FakeHttp(
        (_) async => _json(401, {
          'error': 'invalid_credentials',
          'message': 'Incorrect Station ID, Member ID or PIN.',
        }),
      );
      final error = await _signInError(_service(fake));
      expect(error.failure, MemberAuthFailure.invalidCredentials);
    });

    test('locked account reports the lock and its end time', () async {
      final until = DateTime.now().toUtc().add(const Duration(minutes: 15));
      final fake = _FakeHttp(
        (_) async => _json(423, {
          'error': 'account_locked',
          'message': 'Too many incorrect PIN attempts.',
          'locked_until': until.toIso8601String(),
        }),
      );
      final error = await _signInError(_service(fake));
      expect(error.failure, MemberAuthFailure.accountLocked);
      expect(error.lockedUntil, isNotNull);
    });

    test('deactivated account is reported', () async {
      final fake = _FakeHttp(
        (_) async => _json(403, {
          'error': 'account_deactivated',
          'message': 'This responder account is deactivated.',
        }),
      );
      final error = await _signInError(_service(fake));
      expect(error.failure, MemberAuthFailure.accountDeactivated);
    });

    test('no network is reported as a network failure', () async {
      final fake = _FakeHttp((_) async => throw http.ClientException('down'));
      final error = await _signInError(_service(fake));
      expect(error.failure, MemberAuthFailure.network);
    });

    test('a success reply without a token is not accepted', () async {
      final fake = _FakeHttp((_) async => _json(200, {'success': true}));
      final error = await _signInError(_service(fake));
      expect(error.failure, MemberAuthFailure.unavailable);
    });
  });
}
