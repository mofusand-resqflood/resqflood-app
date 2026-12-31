import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/features/resident/auth/sign_in_screen.dart';
import 'package:resqflood_app/features/resident/auth/sign_up_screen.dart';
import 'package:resqflood_app/services/phone_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// RQF-300 (sign up form) and RQF-303 (sign in). The phone service is faked.
class _FakeAuth extends PhoneAuthService {
  _FakeAuth({this.error});

  final Object? error;
  final List<Map<String, Object?>> sent = [];

  @override
  Future<void> sendOtp({
    required String phone,
    String? fullName,
    String? homeAddress,
    bool shouldCreateUser = true,
    String role = 'resident',
  }) async {
    sent.add({
      'phone': phone,
      'fullName': fullName,
      'homeAddress': homeAddress,
      'shouldCreateUser': shouldCreateUser,
    });
    final e = error;
    if (e != null) throw e;
  }
}

Widget _app(Widget home) {
  return MaterialApp(
    home: home,
    onGenerateRoute: (settings) {
      if (settings.name == AppRoutes.otp) {
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(body: Text('OTP SCREEN')),
        );
      }
      if (settings.name == AppRoutes.signUp) {
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(body: Text('SIGN UP SCREEN')),
        );
      }
      return null;
    },
  );
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  group('RQF-300 Sign Up form', () {
    Future<void> fill(
      WidgetTester tester, {
      String name = 'Nur Aisyah',
      String phone = '12-345 0001',
      String address = 'No. 12, Jalan Seri Muda, Shah Alam',
    }) async {
      await tester.enterText(_field('Full Name *'), name);
      await tester.enterText(_field('Phone Number *'), phone);
      await tester.enterText(_field('Home Address *'), address);
    }

    Future<void> submit(WidgetTester tester) async {
      final consent = find.byKey(const Key('privacy_consent'));
      await tester.ensureVisible(consent);
      if (tester.widget<CheckboxListTile>(consent).value != true) {
        await tester.tap(consent);
        await tester.pump();
      }
      await tester.ensureVisible(find.text('Send Verification Code'));
      await tester.tap(find.text('Send Verification Code'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('all three fields are required', (tester) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(SignUpScreen(authService: auth)));

      await submit(tester);

      expect(find.text('Full name is required'), findsOneWidget);
      expect(find.text('Phone number is required'), findsOneWidget);
      expect(find.text('Home address is required'), findsOneWidget);
      expect(auth.sent, isEmpty);
    });

    testWidgets('short name and short address are refused', (tester) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(SignUpScreen(authService: auth)));

      await fill(tester, name: 'Al', address: 'Jalan 1');
      await submit(tester);

      expect(
        find.text('Full name must be at least 3 characters'),
        findsOneWidget,
      );
      expect(find.text('Please enter a complete home address'), findsOneWidget);
      expect(auth.sent, isEmpty);
    });

    testWidgets('a wrong phone number is refused', (tester) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(SignUpScreen(authService: auth)));

      await fill(tester, phone: '123');
      await submit(tester);

      expect(
        find.text('Enter a valid +60 mobile number (e.g. 12-345 6789)'),
        findsOneWidget,
      );
      expect(auth.sent, isEmpty);
    });

    testWidgets('valid form sends the OTP with a +60 number and opens OTP', (
      tester,
    ) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(SignUpScreen(authService: auth)));

      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();

      expect(auth.sent, hasLength(1));
      expect(auth.sent.single['phone'], '+60123450001');
      expect(auth.sent.single['fullName'], 'Nur Aisyah');
      expect(auth.sent.single['shouldCreateUser'], isTrue);
      expect(find.text('OTP SCREEN'), findsOneWidget);
    });
  });

  group('RQF-303 Sign In screen', () {
    Future<void> signIn(WidgetTester tester, String phone) async {
      await tester.enterText(_field('Phone Number *'), phone);
      await tester.tap(find.text('Send Verification Code'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('only a phone number is asked for', (tester) async {
      await tester.pumpWidget(_app(SignInScreen(authService: _FakeAuth())));

      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Phone Number *'), findsOneWidget);
    });

    testWidgets('a registered number gets an OTP and never creates a user', (
      tester,
    ) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(_app(SignInScreen(authService: auth)));

      await signIn(tester, '12-345 0001');
      await tester.pumpAndSettle();

      expect(auth.sent.single['phone'], '+60123450001');
      expect(auth.sent.single['shouldCreateUser'], isFalse);
      expect(find.text('OTP SCREEN'), findsOneWidget);
    });

    testWidgets('an unknown number shows the message and a Sign up link', (
      tester,
    ) async {
      final auth = _FakeAuth(
        error: AuthException('User not found', code: 'user_not_found'),
      );
      await tester.pumpWidget(_app(SignInScreen(authService: auth)));

      await signIn(tester, '19-999 9999');

      expect(
        find.text(
          'No account was found for this phone number. Please sign up first.',
        ),
        findsOneWidget,
      );
      expect(find.text('OTP SCREEN'), findsNothing);

      await tester.tap(find.text('Sign up'));
      await tester.pumpAndSettle();
      expect(find.text('SIGN UP SCREEN'), findsOneWidget);
    });

    testWidgets('signups-not-allowed error also means no account', (
      tester,
    ) async {
      final auth = _FakeAuth(
        error: AuthException(
          'Signups not allowed for otp',
          code: 'otp_disabled',
        ),
      );
      await tester.pumpWidget(_app(SignInScreen(authService: auth)));

      await signIn(tester, '19-999 9999');

      expect(find.text('Sign up'), findsOneWidget);
    });

    testWidgets('the message disappears when the number is edited', (
      tester,
    ) async {
      final auth = _FakeAuth(
        error: AuthException('User not found', code: 'user_not_found'),
      );
      await tester.pumpWidget(_app(SignInScreen(authService: auth)));

      await signIn(tester, '19-999 9999');
      expect(find.text('Sign up'), findsOneWidget);

      await tester.enterText(_field('Phone Number *'), '12-345 0001');
      await tester.pump();
      expect(find.text('Sign up'), findsNothing);
    });
  });
}
