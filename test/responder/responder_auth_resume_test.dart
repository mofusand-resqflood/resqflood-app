// RQF-385: coming back to the app must not reset the responder screen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/auth_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Session _session() => Session(
  accessToken: 'test-access-token',
  refreshToken: 'test-refresh-token',
  tokenType: 'bearer',
  user: User(
    id: 'c0000000-0000-4000-8000-000000000001',
    aud: 'authenticated',
    appMetadata: const {},
    userMetadata: const {},
    createdAt: '2026-01-01T00:00:00.000Z',
  ),
);

Map<String, dynamic> _responder({bool active = true}) => {
  'role': 'first_responder',
  'is_active': active,
  'approval_status': 'approved',
};

/// Stands in for the responder shell: remembers a tapped tab.
class _FakeShell extends StatefulWidget {
  const _FakeShell();

  @override
  State<_FakeShell> createState() => _FakeShellState();
}

class _FakeShellState extends State<_FakeShell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text('tab $tab'),
        TextButton(
          onPressed: () => setState(() => tab = 3),
          child: const Text('go'),
        ),
      ],
    ),
  );
}

void main() {
  Future<void> pumpGate(
    WidgetTester tester,
    Future<ProfileData?> Function(String) loader,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          sessionOverride: _session(),
          requiredRole: 'first_responder',
          profileLoader: loader,
          child: const _FakeShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void backToTheApp(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets('same account: tab is kept after coming back', (tester) async {
    var loads = 0;
    await pumpGate(tester, (_) async {
      loads++;
      return _responder();
    });

    await tester.tap(find.text('go'));
    await tester.pump();
    expect(find.text('tab 3'), findsOneWidget);

    backToTheApp(tester);
    await tester.pumpAndSettle();

    expect(loads, 2); // the account was checked again
    expect(find.text('tab 3'), findsOneWidget); // but the screen stayed
  });

  testWidgets('no connection: screen stays, no error page', (tester) async {
    var online = true;
    await pumpGate(tester, (_) async {
      if (!online) throw Exception('Failed to fetch');
      return _responder();
    });

    await tester.tap(find.text('go'));
    await tester.pump();

    online = false;
    backToTheApp(tester);
    await tester.pumpAndSettle();

    expect(find.text('tab 3'), findsOneWidget);
    expect(find.textContaining('could not be verified'), findsNothing);
  });

  testWidgets('deactivated account is still blocked', (tester) async {
    var active = true;
    await pumpGate(tester, (_) async => _responder(active: active));
    expect(find.text('tab 0'), findsOneWidget);

    active = false;
    backToTheApp(tester);
    await tester.pumpAndSettle();

    expect(find.text('tab 0'), findsNothing);
    expect(find.textContaining('inactive'), findsOneWidget);
  });
}
