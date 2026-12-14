import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/features/auth/role_selection_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
 
Widget _app() {
  return MaterialApp(
    home: const RoleSelectionScreen(),
    routes: {
      AppRoutes.signIn: (_) =>
          const Scaffold(body: Text('RESIDENT_SIGN_IN_ROUTE')),
      AppRoutes.responderLogin: (_) =>
          const Scaffold(body: Text('RESPONDER_LOGIN_ROUTE')),
      AppRoutes.shelterLogin: (_) =>
          const Scaffold(body: Text('SHELTER_LOGIN_ROUTE')),
    },
  );
}
 
Future<void> _openCard(WidgetTester tester, String title) async {
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
 
  final card = find.text(title);
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  await tester.tap(card);
  await tester.pumpAndSettle();
}
 
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
 
  group('RQF-405 RoleSelectionScreen', () {
    testWidgets('shows the three role cards', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
 
      expect(find.text('Resident'), findsOneWidget);
      expect(find.text('First Responder'), findsOneWidget);
      expect(find.text('Shelter Manager'), findsOneWidget);
    });
 
    testWidgets('choosing a role opens nothing until a card is tapped', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
 
      expect(find.text('RESIDENT_SIGN_IN_ROUTE'), findsNothing);
      expect(find.text('RESPONDER_LOGIN_ROUTE'), findsNothing);
      expect(find.text('SHELTER_LOGIN_ROUTE'), findsNothing);
    });
 
    testWidgets('Resident card opens the phone OTP sign-in', (tester) async {
      await _openCard(tester, 'Resident');
 
      expect(find.text('RESIDENT_SIGN_IN_ROUTE'), findsOneWidget);
    });
 
    testWidgets('First Responder card opens the Station ID login', (
      tester,
    ) async {
      await _openCard(tester, 'First Responder');
 
      expect(find.text('RESPONDER_LOGIN_ROUTE'), findsOneWidget);
    });
 
    testWidgets('Shelter Manager card opens the phone OTP login', (
      tester,
    ) async {
      await _openCard(tester, 'Shelter Manager');
 
      expect(find.text('SHELTER_LOGIN_ROUTE'), findsOneWidget);
    });
  });
}
 