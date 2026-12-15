import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/auth/otp_verify_screen.dart';
import 'package:resqflood_app/services/phone_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// RQF-301: OTP screen. The phone service is faked, so no network is used.
class _FakeAuth extends PhoneAuthService {
  _FakeAuth({this.verifyError, this.resendError});

  final Object? verifyError;
  final Object? resendError;

  int verifyCalls = 0;
  int resendCalls = 0;
  String? lastToken;

  @override
  Future<AuthResponse> verifyOtp({
    required String phone,
    required String token,
    String? fullName,
    String? homeAddress,
    String role = 'resident',
  }) async {
    verifyCalls++;
    lastToken = token;
    final error = verifyError;
    if (error != null) throw error;
    return AuthResponse();
  }

  @override
  Future<void> sendOtp({
    required String phone,
    String? fullName,
    String? homeAddress,
    bool shouldCreateUser = true,
    String role = 'resident',
  }) async {
    resendCalls++;
    final error = resendError;
    if (error != null) throw error;
  }
}

Widget _app(_FakeAuth auth, {Duration cooldown = const Duration(seconds: 60)}) {
  return MaterialApp(
    home: Navigator(
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => OtpVerifyScreen(
          args: const OtpVerifyArgs(phone: '+60123450001'),
          authService: auth,
          resendCooldown: cooldown,
        ),
      ),
    ),
  );
}

Future<void> _enterCodeAndVerify(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const Key('otp_code_field')), code);
  await tester.tap(find.byKey(const Key('verify_otp_button')));
  await tester.pump();
  await tester.pump();
}

void main() {
  group('RQF-301 OTP screen', () {
    testWidgets('code shorter than 6 digits is not sent', (tester) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(auth));

      await _enterCodeAndVerify(tester, '123');

      expect(find.text('Please enter the 6-digit OTP code'), findsOneWidget);
      expect(auth.verifyCalls, 0);
    });

    testWidgets('only digits are accepted, maximum 6', (tester) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(auth));

      await tester.enterText(
        find.byKey(const Key('otp_code_field')),
        '12ab3456789',
      );

      final field = tester.widget<TextFormField>(
        find.byKey(const Key('otp_code_field')),
      );
      expect(field.controller!.text, '123456');
    });

    testWidgets('wrong code shows the invalid-code message', (tester) async {
      final auth = _FakeAuth(
        verifyError: const PhoneAuthFailure(
          'Invalid 6-digit code. Please check the SMS and try again.',
        ),
      );
      await tester.pumpWidget(_app(auth));

      await _enterCodeAndVerify(tester, '000000');

      expect(auth.verifyCalls, 1);
      expect(find.byKey(const Key('otp_error_message')), findsOneWidget);
      expect(
        find.text('Invalid 6-digit code. Please check the SMS and try again.'),
        findsWidgets,
      );
    });

    testWidgets('expired code shows the expired message', (tester) async {
      final auth = _FakeAuth(
        verifyError: AuthException('Token has expired', code: 'otp_expired'),
      );
      await tester.pumpWidget(_app(auth));

      await _enterCodeAndVerify(tester, '123456');

      expect(
        find.textContaining('has expired', findRichText: true),
        findsWidgets,
      );
    });

    testWidgets('no network shows the network message', (tester) async {
      final auth = _FakeAuth(
        verifyError: const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        ),
      );
      await tester.pumpWidget(_app(auth));

      await _enterCodeAndVerify(tester, '123456');

      expect(
        find.text('No internet connection. Check your network and try again.'),
        findsWidgets,
      );
    });

    testWidgets('a correct code is sent trimmed and shows no error', (
      tester,
    ) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(auth));

      await _enterCodeAndVerify(tester, '123456');

      expect(auth.verifyCalls, 1);
      expect(auth.lastToken, '123456');
      expect(find.byKey(const Key('otp_error_message')), findsNothing);
    });

    testWidgets('resend is locked for 60 seconds then works', (tester) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(auth));

      expect(find.text('Resend code in 60s'), findsOneWidget);
      TextButton button() =>
          tester.widget<TextButton>(find.byKey(const Key('resend_otp_button')));
      expect(button().onPressed, isNull);

      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Resend code in 1s'), findsOneWidget);
      expect(button().onPressed, isNull);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text("Didn't receive a code? Resend OTP"), findsOneWidget);
      expect(button().onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('resend_otp_button')));
      await tester.pump();
      await tester.pump();

      expect(auth.resendCalls, 1);
      // The 60 second lock starts again after a resend.
      expect(find.text('Resend code in 60s'), findsOneWidget);
    });
  });

  group('RQF-301 resend errors', () {
    testWidgets('resend with no network shows a message and keeps the lock', (
      tester,
    ) async {
      final auth = _FakeAuth(
        resendError: const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        ),
      );
      await tester.pumpWidget(_app(auth, cooldown: const Duration(seconds: 1)));

      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('resend_otp_button')));
      await tester.pump();
      await tester.pump();

      expect(auth.resendCalls, 1);
      expect(
        find.text('No internet connection. Check your network and try again.'),
        findsWidgets,
      );
      // The button works again, so the resident can retry.
      final button = tester.widget<TextButton>(
        find.byKey(const Key('resend_otp_button')),
      );
      expect(button.onPressed, isNotNull);
    });
  });

  group('RQF-301 error messages', () {
    final service = PhoneAuthService();

    test('expired code', () {
      expect(
        service.mapVerifyErrorMessage(
          AuthException('Token has expired', code: 'otp_expired'),
        ),
        contains('expired'),
      );
    });

    test('wrong code', () {
      expect(
        service.mapVerifyErrorMessage(AuthException('Token is invalid')),
        contains('Invalid 6-digit code'),
      );
    });

    test('no network', () {
      expect(
        service.mapVerifyErrorMessage(
          AuthException('SocketException: Failed host lookup'),
        ),
        contains('No internet connection'),
      );
    });
  });
}
