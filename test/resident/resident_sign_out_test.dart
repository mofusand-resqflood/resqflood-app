import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/auth_gate.dart';
import 'package:resqflood_app/features/auth/role_selection_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// RQF-303: a resident session opens the resident area, a signed-out user
// does not, and the sign out then sign in loop works. The resident shell is
// replaced by a plain Text child because the real shell needs Supabase.
Session _session() => Session(
  accessToken: 'test-access-token',
  refreshToken: 'test-refresh-token',
  tokenType: 'bearer',
  user: User(
    id: '30300000-0000-4000-8000-000000000001',
    aud: 'authenticated',
    appMetadata: const {},
    userMetadata: const {},
    createdAt: '2026-01-01T00:00:00.000Z',
  ),
);

Map<String, dynamic> _profile(String role) => {
  'role': role,
  'is_active': true,
  'approval_status': 'approved',
};

Widget _gate(ValueNotifier<Session?> sessions, {String role = 'resident'}) =>
    MaterialApp(
      home: AuthGate(
        requiredRole: 'resident',
        sessionListenable: sessions,
        profileLoader: (_) async => _profile(role),
        child: const Text('RESIDENT AREA'),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a signed-in resident opens the resident area', (tester) async {
    final sessions = ValueNotifier<Session?>(_session());
    await tester.pumpWidget(_gate(sessions));

    // While the profile loads, a spinner is shown.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.text('RESIDENT AREA'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    sessions.dispose();
  });

  testWidgets('a signed-out user does not reach the resident area', (
    tester,
  ) async {
    final sessions = ValueNotifier<Session?>(null);
    await tester.pumpWidget(_gate(sessions));
    await tester.pumpAndSettle();

    expect(find.text('RESIDENT AREA'), findsNothing);
    expect(find.byType(RoleSelectionScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    sessions.dispose();
  });

  testWidgets('sign out then sign in again works', (tester) async {
    final sessions = ValueNotifier<Session?>(_session());
    await tester.pumpWidget(_gate(sessions));
    await tester.pumpAndSettle();
    expect(find.text('RESIDENT AREA'), findsOneWidget);

    // Sign out.
    sessions.value = null;
    await tester.pumpAndSettle();
    expect(find.text('RESIDENT AREA'), findsNothing);
    expect(find.byType(RoleSelectionScreen), findsOneWidget);

    // Sign in again.
    sessions.value = _session();
    await tester.pumpAndSettle();
    expect(find.text('RESIDENT AREA'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    sessions.dispose();
  });

  testWidgets('a responder account cannot open the resident area', (
    tester,
  ) async {
    final sessions = ValueNotifier<Session?>(_session());
    await tester.pumpWidget(_gate(sessions, role: 'first_responder'));
    await tester.pumpAndSettle();

    expect(find.text('RESIDENT AREA'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    sessions.dispose();
  });
}
