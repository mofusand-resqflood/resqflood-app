import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/features/resident/auth/otp_verify_screen.dart';
import 'package:resqflood_app/features/shelter/auth/phone_login_screen.dart';
import 'package:resqflood_app/services/phone_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakePhoneAuthService extends PhoneAuthService {
  String? lastSentPhone;
  String? lastSentRole;
  bool? lastShouldCreateUser;

  String? lastVerifiedPhone;
  String? lastVerifiedToken;
  String? lastVerifiedRole;

  Object? sendError;
  Object? verifyError;

  @override
  Future<void> sendOtp({
    required String phone,
    String? fullName,
    String? homeAddress,
    bool shouldCreateUser = true,
    String role = 'resident',
  }) async {
    lastSentPhone = formatMalaysianPhone(phone);
    lastSentRole = role;
    lastShouldCreateUser = shouldCreateUser;

    if (sendError != null) {
      throw sendError!;
    }
  }

  @override
  Future<AuthResponse> verifyOtp({
    required String phone,
    required String token,
    String? fullName,
    String? homeAddress,
    String role = 'resident',
  }) async {
    lastVerifiedPhone = formatMalaysianPhone(phone);
    lastVerifiedToken = token;
    lastVerifiedRole = role;

    if (verifyError != null) {
      final err = verifyError!;
      if (err is SocketException) {
        throw const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        );
      }
      if (err is TimeoutException) {
        throw const PhoneAuthFailure(
          'Network request timed out. Check your connection and try again.',
        );
      }
      if (err is AuthException) {
        throw PhoneAuthFailure(mapVerifyErrorMessage(err));
      }
      throw err;
    }

    return AuthResponse();
  }
}

void main() {
  group('Shelter Manager PhoneLoginScreen (+60 validation & OTP flow)', () {
    testWidgets('rejects empty and invalid +60 phone numbers', (tester) async {
      final fakeAuth = _FakePhoneAuthService();

      await tester.pumpWidget(
        MaterialApp(home: PhoneLoginScreen(authService: fakeAuth)),
      );

      await tester.tap(find.byKey(const Key('send_one_time_code_button')));
      await tester.pump();
      expect(find.text('Phone number is required'), findsOneWidget);
      expect(fakeAuth.lastSentPhone, isNull);

      await tester.enterText(
        find.byKey(const Key('shelter_phone_field')),
        '12345',
      );
      await tester.tap(find.byKey(const Key('send_one_time_code_button')));
      await tester.pump();
      expect(
        find.text('Enter a valid +60 mobile number (e.g. 12-345 6789)'),
        findsOneWidget,
      );
      expect(fakeAuth.lastSentPhone, isNull);
    });

    testWidgets(
      'accepts valid +60 number, sends OTP as shelter_manager, and navigates to OtpVerifyScreen',
      (tester) async {
        final fakeAuth = _FakePhoneAuthService();

        await tester.pumpWidget(
          MaterialApp(
            home: PhoneLoginScreen(authService: fakeAuth),
            routes: {
              AppRoutes.otp: (_) => OtpVerifyScreen(
                authService: fakeAuth,
                resendCooldown: const Duration(seconds: 60),
              ),
            },
          ),
        );

        await tester.enterText(
          find.byKey(const Key('shelter_phone_field')),
          '12-345 6789',
        );
        await tester.tap(find.byKey(const Key('send_one_time_code_button')));
        await tester.pumpAndSettle();

        expect(fakeAuth.lastSentPhone, '+60123456789');
        expect(fakeAuth.lastSentRole, 'shelter_manager');
        expect(fakeAuth.lastShouldCreateUser, isTrue);

        expect(find.text('Verify and Enter Dashboard'), findsOneWidget);
        expect(find.text('Resend code in 60s'), findsOneWidget);
      },
    );

    testWidgets('displays network error when sending OTP offline', (
      tester,
    ) async {
      final fakeAuth = _FakePhoneAuthService()
        ..sendError = const PhoneAuthFailure(
          'No internet connection. Check your network and try again.',
        );

      await tester.pumpWidget(
        MaterialApp(home: PhoneLoginScreen(authService: fakeAuth)),
      );

      await tester.enterText(
        find.byKey(const Key('shelter_phone_field')),
        '+601112345678',
      );
      await tester.tap(find.byKey(const Key('send_one_time_code_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelter_login_error')), findsOneWidget);
      expect(
        find.text('No internet connection. Check your network and try again.'),
        findsWidgets,
      );
    });
  });

  group(
    'OtpVerifyScreen (shelter_manager verification, errors & 60s resend)',
    () {
      testWidgets(
        'shows error on wrong or expired OTP and enforces 60s resend timer',
        (tester) async {
          final fakeAuth = _FakePhoneAuthService()
            ..verifyError = const AuthException(
              'Token has expired or is invalid',
              code: 'otp_expired',
            );

          await tester.pumpWidget(
            MaterialApp(
              home: OtpVerifyScreen(
                args: const OtpVerifyArgs(
                  phone: '+60123456789',
                  role: 'shelter_manager',
                ),
                authService: fakeAuth,
                resendCooldown: const Duration(seconds: 60),
              ),
            ),
          );

          // Resend button is disabled during the 60s countdown.
          final resendButton = tester.widget<TextButton>(
            find.byKey(const Key('resend_otp_button')),
          );
          expect(resendButton.onPressed, isNull);
          expect(find.text('Resend code in 60s'), findsOneWidget);

          // Enter 6-digit OTP and submit.
          await tester.enterText(
            find.byKey(const Key('otp_code_field')),
            '000000',
          );
          await tester.tap(find.byKey(const Key('verify_otp_button')));
          await tester.pumpAndSettle();

          expect(fakeAuth.lastVerifiedPhone, '+60123456789');
          expect(fakeAuth.lastVerifiedToken, '000000');
          expect(fakeAuth.lastVerifiedRole, 'shelter_manager');
          expect(find.byKey(const Key('otp_error_message')), findsOneWidget);
          expect(
            find.text(
              'This verification code has expired. Tap Resend OTP for a new 6-digit code.',
            ),
            findsWidgets,
          );

          // Advance clock by 60 seconds -> resend becomes enabled.
          await tester.pump(const Duration(seconds: 60));
          expect(
            find.text("Didn't receive a code? Resend OTP"),
            findsOneWidget,
          );
          final enabledResend = tester.widget<TextButton>(
            find.byKey(const Key('resend_otp_button')),
          );
          expect(enabledResend.onPressed, isNotNull);
        },
      );

      testWidgets('verifies 6-digit OTP for shelter_manager and pops to root', (
        tester,
      ) async {
        final fakeAuth = _FakePhoneAuthService();

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => OtpVerifyScreen(
                          args: const OtpVerifyArgs(
                            phone: '+60123456789',
                            role: 'shelter_manager',
                          ),
                          authService: fakeAuth,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open OTP'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open OTP'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('otp_code_field')),
          '123456',
        );
        await tester.tap(find.byKey(const Key('verify_otp_button')));
        await tester.pumpAndSettle();

        expect(fakeAuth.lastVerifiedToken, '123456');
        expect(fakeAuth.lastVerifiedRole, 'shelter_manager');
        expect(find.text('Open OTP'), findsOneWidget);
      });
    },
  );
}
