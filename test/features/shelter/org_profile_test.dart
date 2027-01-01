// RQF-435: organisation profile, recognition status and Log Out.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/profile/org_profile_sheet.dart';
import 'package:resqflood_app/services/org_profile_service.dart';

OrgProfileSnapshot _snapshot({
  required String name,
  required String code,
  String registration = '',
  String status = 'pending',
  DateTime? expires,
  List<String> zones = const [],
  List<String> capabilities = const [],
  List<String> equipment = const [],
  List<OrgVolunteer> volunteers = const [],
}) => OrgProfileSnapshot(
  organisationName: name,
  organisationCode: code,
  organisationIsActive: true,
  shelterName: '$name Shelter',
  shelterAddress: '1 Jalan Banjir',
  shelterZone: 'Zone A',
  contactPhone: '0312345678',
  capacity: 100,
  currentOccupancy: 40,
  shelterStatus: 'open',
  volunteers: volunteers,
  registrationNumber: registration,
  recognitionStatus: status,
  recognitionExpiresAt: expires,
  authorisedZones: zones,
  capabilities: capabilities,
  equipment: equipment,
);

// The two real test organisations, as they are on the hosted database.
final _mercy = _snapshot(
  name: 'Mercy Malaysia',
  code: 'MERCY',
  registration: 'NADMA/MM/2024/002',
  status: 'active_field_pass',
  zones: ['Petaling Jaya', 'Subang Jaya'],
  capabilities: ['Medical aid', 'Supply delivery'],
  equipment: ['Ambulances', 'Medical kits'],
  volunteers: [
    OrgVolunteer(name: 'Aini Mercy', skills: ['First aid']),
    OrgVolunteer(name: 'Budi Mercy', skills: ['Driver', 'Boat']),
  ],
);

final _rcm = _snapshot(
  name: 'Red Crescent Malaysia',
  code: 'RCM',
  registration: 'NADMA/RC/2024/001',
  status: 'nadma_verified',
  expires: DateTime.now().add(const Duration(days: 365)),
  zones: ['Shah Alam', 'Klang', 'Petaling Jaya'],
  capabilities: ['Flood rescue', 'Medical aid', 'Food distribution'],
  equipment: ['4x4 vehicles', 'Rescue boats'],
  volunteers: [
    OrgVolunteer(name: 'Chong RCM', skills: ['Rescue']),
  ],
);

Future<void> _scrollTo(WidgetTester tester, Finder target) =>
    tester.scrollUntilVisible(
      target,
      300,
      scrollable: find.descendant(
        of: find.byType(OrgProfileSheet),
        matching: find.byType(Scrollable),
      ),
    );

final _dialogLogOut = find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(FilledButton, 'Log Out'),
);

Future<void> _open(
  WidgetTester tester,
  OrgProfileSnapshot profile, {
  Future<void> Function()? onSignOut,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => OrgProfileSheet(
                  loadProfile: () async => profile,
                  onSignOut: onSignOut,
                ),
              ),
              child: const Text('open profile'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open profile'));
  await tester.pumpAndSettle();
}

void main() {
  group('Reading list and status values', () {
    test('a list column can be a list or {a,b} text', () {
      expect(OrgProfileService.parseStringList(['a', ' b ', '']), ['a', 'b']);
      expect(OrgProfileService.parseStringList('{Shah Alam,"Petaling Jaya"}'), [
        'Shah Alam',
        'Petaling Jaya',
      ]);
      expect(OrgProfileService.parseStringList(null), isEmpty);
      expect(OrgProfileService.parseStringList('{}'), isEmpty);
    });

    test('an unknown or missing status is pending', () {
      expect(
        OrgProfileService.normaliseRecognitionStatus('NADMA_Verified'),
        'nadma_verified',
      );
      expect(
        OrgProfileService.normaliseRecognitionStatus('active_field_pass'),
        'active_field_pass',
      );
      expect(OrgProfileService.normaliseRecognitionStatus(null), 'pending');
      expect(
        OrgProfileService.normaliseRecognitionStatus('suspended'),
        'pending',
      );
    });

    test('verified status stops counting after the end date', () {
      final past = DateTime.now().subtract(const Duration(days: 1));
      final expired = _snapshot(
        name: 'Old',
        code: 'OLD',
        status: 'nadma_verified',
        expires: past,
      );

      expect(expired.isRecognitionExpired, isTrue);
      expect(expired.isNadmaVerified, isFalse);
      expect(expired.recognitionLabel, 'Recognition Expired');
      expect(_rcm.recognitionLabel, 'NADMA Verified');
      expect(_mercy.recognitionLabel, 'Active Field Pass');
    });
  });

  group('Organisation profile sheet with 2 organisations', () {
    testWidgets('shows Mercy Malaysia with its own data only', (tester) async {
      await _open(tester, _mercy);

      expect(find.text('Mercy Malaysia'), findsWidgets);
      expect(find.text('Active Field Pass'), findsOneWidget);
      expect(find.text('NADMA Verified'), findsNothing);
      expect(find.text('NADMA/MM/2024/002'), findsOneWidget);
      expect(find.text('Subang Jaya'), findsOneWidget);
      await _scrollTo(tester, find.text('Active volunteers (2)'));
      expect(find.text('Active volunteers (2)'), findsOneWidget);
      expect(find.text('Aini Mercy'), findsOneWidget);
      await _scrollTo(tester, find.text('Ambulances'));
      expect(find.text('Ambulances'), findsOneWidget);
      expect(find.text('Medical aid'), findsOneWidget);

      // Nothing from the other organisation.
      expect(find.text('Shah Alam'), findsNothing);
      expect(find.text('Rescue boats'), findsNothing);
      expect(find.text('NADMA/RC/2024/001'), findsNothing);
    });

    testWidgets('shows Red Crescent with NADMA Verified and its end date', (
      tester,
    ) async {
      await _open(tester, _rcm);

      expect(find.text('NADMA Verified'), findsOneWidget);
      expect(find.text('Active Field Pass'), findsNothing);
      expect(find.textContaining('Valid until'), findsOneWidget);
      expect(find.text('NADMA/RC/2024/001'), findsOneWidget);
      expect(find.text('Shah Alam'), findsOneWidget);
      await _scrollTo(tester, find.text('Active volunteers (1)'));
      expect(find.text('Active volunteers (1)'), findsOneWidget);
      expect(find.text('Chong RCM'), findsOneWidget);
      await _scrollTo(tester, find.text('Rescue boats'));
      expect(find.text('Rescue boats'), findsOneWidget);

      expect(find.text('Subang Jaya'), findsNothing);
      expect(find.text('Ambulances'), findsNothing);
      expect(find.text('NADMA/MM/2024/002'), findsNothing);
    });

    testWidgets('no registration number says Not provided, not the code', (
      tester,
    ) async {
      await _open(tester, _snapshot(name: 'New Org', code: 'NEWORG'));

      expect(find.text('Not provided'), findsOneWidget);
      expect(find.text('Pending Recognition'), findsOneWidget);
      expect(
        find.byKey(const Key('recognition_registration_number')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('recognition_registration_number')),
            )
            .data,
        'Not provided',
      );
    });

    testWidgets('an expired recognition is shown as expired', (tester) async {
      await _open(
        tester,
        _snapshot(
          name: 'Old Org',
          code: 'OLD',
          status: 'nadma_verified',
          expires: DateTime.now().subtract(const Duration(days: 3)),
        ),
      );

      expect(find.text('Recognition Expired'), findsOneWidget);
      expect(find.text('NADMA Verified'), findsNothing);
      expect(find.textContaining('Expired on'), findsOneWidget);
    });
  });

  group('Log Out', () {
    Future<void> tapLogout(WidgetTester tester) async {
      final button = find.byKey(const Key('org_profile_logout_button'));
      await tester.scrollUntilVisible(
        button,
        300,
        scrollable: find.descendant(
          of: find.byType(OrgProfileSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('asks first, then signs out and closes the sheet', (
      tester,
    ) async {
      var signedOut = 0;
      await _open(tester, _mercy, onSignOut: () async => signedOut++);

      await tapLogout(tester);
      expect(find.text('Log out?'), findsOneWidget);
      expect(signedOut, 0);

      await tester.tap(_dialogLogOut);
      await tester.pumpAndSettle();

      expect(signedOut, 1);
      expect(find.byType(OrgProfileSheet), findsNothing);
    });

    testWidgets('Cancel keeps the user signed in', (tester) async {
      var signedOut = 0;
      await _open(tester, _mercy, onSignOut: () async => signedOut++);

      await tapLogout(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(signedOut, 0);
      expect(find.byType(OrgProfileSheet), findsOneWidget);
    });

    testWidgets('a failed sign out shows a message', (tester) async {
      await _open(
        tester,
        _mercy,
        onSignOut: () async => throw Exception('network'),
      );

      await tapLogout(tester);
      await tester.tap(_dialogLogOut);
      await tester.pumpAndSettle();

      expect(
        find.text('Log out could not finish. Please retry.'),
        findsOneWidget,
      );
    });
  });
}
