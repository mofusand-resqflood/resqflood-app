import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/auth_gate.dart';
import 'package:resqflood_app/features/shelter/auth/manager_pending_approval_screen.dart';
import 'package:resqflood_app/features/shelter/shelter_shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Session _fakeSession({
  String userId = 'mgr-123',
  String phone = '+60123456789',
}) => Session(
  accessToken: 'fake-access-token',
  tokenType: 'bearer',
  user: User(
    id: userId,
    appMetadata: const {'role': 'shelter_manager'},
    userMetadata: const {},
    aud: 'authenticated',
    phone: phone,
    createdAt: '2026-01-01T00:00:00.000Z',
  ),
);

void main() {
  group(
    'RQF-407 Shelter Manager Approval Gate & Pending Screen',
    () {
      testWidgets(
        'unapproved manager sees Waiting for approval and cannot reach dashboard',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: AuthGate(
                sessionOverride: _fakeSession(),
                profileLoader: (_) async => {
                  'role': 'shelter_manager',
                  'is_active': true,
                  'organisation_id':
                      '40300000-0000-4000-8000-000000000101',
                  'shelter_id':
                      '40300000-0000-4000-8000-000000000201',
                  'phone': '+60123456789',
                  'approval_status': 'pending',
                  'organisation': 'JKM Pahang',
                  'authorised_zones': const <String>[],
                },
              ),
            ),
          );

          await tester.pumpAndSettle();

          expect(
            find.byType(ManagerPendingApprovalScreen),
            findsOneWidget,
          );
          expect(find.byType(ShelterShell), findsNothing);
          expect(
            find.text('Waiting for approval'),
            findsOneWidget,
          );
          expect(find.text('+60123456789'), findsOneWidget);
          expect(find.text('JKM Pahang'), findsOneWidget);
        },
      );

      testWidgets(
        'rejected manager sees Account Not Approved and rejection reason',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: AuthGate(
                sessionOverride: _fakeSession(),
                profileLoader: (_) async => {
                  'role': 'shelter_manager',
                  'is_active': true,
                  'organisation_id':
                      '40300000-0000-4000-8000-000000000101',
                  'shelter_id':
                      '40300000-0000-4000-8000-000000000201',
                  'phone': '+60123456789',
                  'approval_status': 'rejected',
                  'rejection_reason':
                      'Unverified PPS assignment letter.',
                },
              ),
            ),
          );

          await tester.pumpAndSettle();

          expect(
            find.byType(ManagerPendingApprovalScreen),
            findsOneWidget,
          );
          expect(find.byType(ShelterShell), findsNothing);
          expect(
            find.text('Account Not Approved'),
            findsOneWidget,
          );
          expect(
            find.text('Unverified PPS assignment letter.'),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'approved manager reaches ShelterShell',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: AuthGate(
                sessionOverride: _fakeSession(),
                profileLoader: (_) async => {
                  'role': 'shelter_manager',
                  'is_active': true,
                  'organisation_id':
                      '40300000-0000-4000-8000-000000000101',
                  'shelter_id':
                      '40300000-0000-4000-8000-000000000201',
                  'phone': '+60123456789',
                  'approval_status': 'approved',
                  'organisation': 'JKM Pahang',
                  'authorised_zones': const [
                    'Temerloh',
                    'Mentakab',
                  ],
                },
              ),
            ),
          );

          await tester.pumpAndSettle();

          expect(find.byType(ShelterShell), findsOneWidget);
          expect(
            find.byType(ManagerPendingApprovalScreen),
            findsNothing,
          );
        },
      );

      testWidgets(
        'Check Approval Status transitions to ShelterShell once approved',
        (tester) async {
          var currentStatus = 'pending';

          await tester.pumpWidget(
            MaterialApp(
              home: AuthGate(
                sessionOverride: _fakeSession(),
                profileLoader: (_) async => {
                  'role': 'shelter_manager',
                  'is_active': true,
                  'organisation_id':
                      '40300000-0000-4000-8000-000000000101',
                  'shelter_id':
                      '40300000-0000-4000-8000-000000000201',
                  'phone': '+60123456789',
                  'approval_status': currentStatus,
                  'organisation': 'JKM Pahang',
                  'authorised_zones':
                      currentStatus == 'approved'
                          ? const ['Temerloh']
                          : const <String>[],
                },
              ),
            ),
          );

          await tester.pumpAndSettle();

          expect(
            find.text('Waiting for approval'),
            findsOneWidget,
          );

          currentStatus = 'approved';

          await tester.tap(
            find.byKey(
              const Key('check_approval_status_button'),
            ),
          );

          await tester.pumpAndSettle();

          expect(find.byType(ShelterShell), findsOneWidget);
          expect(
            find.byType(ManagerPendingApprovalScreen),
            findsNothing,
          );
        },
      );
    },
  );
}
