import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/core/auth_gate.dart';
import 'package:resqflood_app/features/auth/role_selection_screen.dart';
import 'package:resqflood_app/features/responder/responder_shell.dart';
import 'package:resqflood_app/features/shelter/auth/manager_pending_approval_screen.dart';
import 'package:resqflood_app/features/shelter/shelter_shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Session makeSession() => Session(
  accessToken: 'test-access-token',
  refreshToken: 'test-refresh-token',
  tokenType: 'bearer',
  user: User(
    id: '40800000-0000-4000-8000-000000000001',
    aud: 'authenticated',
    // Deliberately misleading: server profile data decides access.
    appMetadata: const {'role': 'shelter_manager'},
    userMetadata: const {},
    createdAt: '2026-01-01T00:00:00.000Z',
  ),
);

Map<String, dynamic> account(
  String role, {
  bool? active = true,
  String status = 'approved',
}) => {
  'role': role,
  'is_active': active,
  'approval_status': status,
  'organisation_id': '40300000-0000-4000-8000-000000000101',
  'shelter_id': '40300000-0000-4000-8000-000000000201',
};

void main() {
  testWidgets(
    'RQF-408 approved active manager reaches the shelter shell',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            sessionOverride: makeSession(),
            profileLoader: (_) async =>
                account('shelter_manager'),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ShelterShell), findsOneWidget);
      expect(find.byType(ResponderShell), findsNothing);
    },
  );

  testWidgets(
    'RQF-357 active responder reaches the responder shell',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            sessionOverride: makeSession(),
            profileLoader: (_) async =>
                account('first_responder'),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ResponderShell), findsOneWidget);
      expect(find.byType(ShelterShell), findsNothing);
    },
  );

  for (final role in ['first_responder', 'shelter_manager']) {
    for (final active in <bool?>[false, null]) {
      testWidgets(
        '$role is blocked when activation is $active',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: AuthGate(
                sessionOverride: makeSession(),
                profileLoader: (_) async =>
                    account(role, active: active),
              ),
            ),
          );

          await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

          expect(find.byType(ResponderShell), findsNothing);
          expect(find.byType(ShelterShell), findsNothing);
          expect(
            find.textContaining('inactive or its activation'),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets(
      '$role can sign out and sign in again',
      (tester) async {
        final sessions = ValueNotifier<Session?>(makeSession());

        await tester.pumpWidget(
          MaterialApp(
            home: AuthGate(
              sessionListenable: sessions,
              profileLoader: (_) async => account(role),
              onSignOutOverride: () async {
                sessions.value = null;
              },
            ),
          ),
        );

        await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

        final shellType = role == 'first_responder'
            ? ResponderShell
            : ShelterShell;

        expect(find.byType(shellType), findsOneWidget);

        await tester.tap(
          find.byKey(
            Key(
              role == 'first_responder'
                  ? 'responder_logout_button'
                  : 'shelter_logout_button',
            ),
          ),
        );

        await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(RoleSelectionScreen), findsOneWidget);
        expect(find.byType(shellType), findsNothing);

        sessions.value = makeSession();
        await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(shellType), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        sessions.dispose();
      },
    );
  }

  for (final status in ['pending', 'rejected']) {
    testWidgets(
      'manager $status cannot enter the shell',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: AuthGate(
              sessionOverride: makeSession(),
              profileLoader: (_) async => account(
                'shelter_manager',
                status: status,
              ),
            ),
          ),
        );

        await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

        expect(
          find.byType(ManagerPendingApprovalScreen),
          findsOneWidget,
        );
        expect(find.byType(ShelterShell), findsNothing);
      },
    );
  }

  testWidgets(
    'approval without tenant IDs is not enough',
    (tester) async {
      final profile = account('shelter_manager')
        ..remove('shelter_id');

      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            sessionOverride: makeSession(),
            profileLoader: (_) async => profile,
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ShelterShell), findsNothing);
      expect(
        find.byType(ManagerPendingApprovalScreen),
        findsOneWidget,
      );
    },
  );

  for (final requiredRole in [
    'first_responder',
    'shelter_manager',
  ]) {
    testWidgets(
      'other roles cannot mount a $requiredRole protected child',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: AuthGate(
              sessionOverride: makeSession(),
              requiredRole: requiredRole,
              profileLoader: (_) async => account('resident'),
              child: const Text('protected child'),
            ),
          ),
        );

        await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('protected child'), findsNothing);
        expect(
          find.textContaining(
            'not available to your account role',
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'an initial restored session is validated again on a new gate',
    (tester) async {
      final sessions = ValueNotifier<Session?>(makeSession());
      var loads = 0;

      Future<ProfileData?> load(String _) async {
        loads++;
        return account('first_responder');
      }

      Widget app() => MaterialApp(
        home: AuthGate(
          sessionListenable: sessions,
          profileLoader: load,
        ),
      );

      await tester.pumpWidget(app());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ResponderShell), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(app());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(loads, 2);
      expect(find.byType(ResponderShell), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      sessions.dispose();
    },
  );

  testWidgets(
    'resuming rechecks a manager who has been deactivated',
    (tester) async {
      var active = true;

      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            sessionOverride: makeSession(),
            profileLoader: (_) async => account(
              'shelter_manager',
              active: active,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ShelterShell), findsOneWidget);

      active = false;

      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ShelterShell), findsNothing);
      expect(
        find.textContaining('inactive or its activation'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'named operational routes are guarded',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              for (final route in [
                AppRoutes.responder,
                AppRoutes.responderRequests,
                AppRoutes.shelter,
                AppRoutes.shelterStock,
              ]) {
                final guarded =
                    AppRoutes.routes[route]!(context);

                expect(guarded, isA<AuthGate>());
                expect(
                  (guarded as AuthGate).requiredRole,
                  route.startsWith('/responder')
                      ? 'first_responder'
                      : 'shelter_manager',
                );
              }

              return const SizedBox.shrink();
            },
          ),
        ),
      );
    },
  );
}
