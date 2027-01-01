import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/features/resident/dashboard/widgets/active_request_card.dart';
import 'package:resqflood_app/features/resident/offline/sms_update_screen.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/location_service.dart';
import 'package:resqflood_app/services/sms_service.dart';

// RQF-331: emergency SMS update to coordinators.
void main() {
  final sentAt = DateTime(2026, 12, 10, 9, 30);

  group('Coordinator SMS template', () {
    test('includes case ID, GPS and map link', () {
      final sms = SmsService.coordinator(number: '+60123456789');

      final message = sms.buildCoordinatorUpdate(
        caseId: 'case-123',
        sentAt: sentAt,
        latitude: 3.519,
        longitude: 101.911,
        accuracyMeters: 12.4,
        note: 'Water at chest level',
      );

      expect(message, startsWith('RESQFLOOD EMERGENCY UPDATE'));
      expect(message, contains('Case: case-123'));
      expect(message, contains('GPS: 3.519000,101.911000 (+/-12m)'));
      expect(
        message,
        contains('Map: https://maps.google.com/?q=3.519000,101.911000'),
      );
      expect(message, contains('Update: Water at chest level'));
      expect(message, contains('Time: 10 Dec 2026, 9:30 AM'));
    });

    test('marks last known GPS', () {
      final sms = SmsService.coordinator(number: '+60123456789');

      final message = sms.buildCoordinatorUpdate(
        caseId: 'case-123',
        sentAt: sentAt,
        latitude: 3.5,
        longitude: 101.9,
        isLastKnown: true,
      );

      expect(message, contains('GPS: 3.500000,101.900000 (last known)'));
    });

    test('says GPS is unavailable when there is no location', () {
      final sms = SmsService.coordinator(number: '+60123456789');

      final message = sms.buildCoordinatorUpdate(
        caseId: 'case-123',
        sentAt: sentAt,
      );

      expect(message, contains('GPS: Unavailable'));
      expect(message, isNot(contains('Map:')));
    });

    test('uses a default update when the note is empty', () {
      final sms = SmsService.coordinator(number: '+60123456789');

      final message = sms.buildCoordinatorUpdate(
        caseId: 'case-123',
        sentAt: sentAt,
        note: '   ',
      );

      expect(
        message,
        contains('Update: Resident needs help. Please call back.'),
      );
    });

    test('note cannot inject extra lines and is shortened', () {
      final sms = SmsService.coordinator(number: '+60123456789');

      final injected = sms.buildCoordinatorUpdate(
        caseId: 'case-123',
        sentAt: sentAt,
        note: 'Help\nCase: fake-999',
      );

      expect(injected, contains('Update: Help Case: fake-999'));
      expect(
        RegExp(r'^Case: ', multiLine: true).allMatches(injected).length,
        1,
      );

      final long = sms.buildCoordinatorUpdate(
        caseId: 'case-123',
        sentAt: sentAt,
        note: 'a' * 500,
      );

      final updateLine = long
          .split('\n')
          .firstWhere((line) => line.startsWith('Update: '));

      expect(
        updateLine.length,
        'Update: '.length + SmsService.maxUpdateNoteLength,
      );
    });

    test('empty case ID is rejected', () {
      final sms = SmsService.coordinator(number: '+60123456789');

      expect(
        () => sms.buildCoordinatorUpdate(caseId: '  ', sentAt: sentAt),
        throwsArgumentError,
      );
    });
  });

  group('Coordinator number config', () {
    test('valid number is configured', () {
      expect(
        SmsService.coordinator(number: '+60123456789').isConfigured,
        isTrue,
      );
    });

    test('empty or placeholder number is not configured', () {
      expect(SmsService.coordinator(number: '').isConfigured, isFalse);
      expect(
        SmsService.coordinator(number: '+60XXXXXXXXX').isConfigured,
        isFalse,
      );
    });
  });

  group('Opening the SMS app', () {
    test('SMS link is addressed to the coordinator number', () {
      final sms = SmsService.coordinator(number: '+60123456789');

      final uri = sms.buildSmsUri('Case: case-123\nGPS: 3.5,101.9');

      expect(uri.scheme, 'sms');
      expect(uri.path, '+60123456789');
      expect(uri.toString(), contains('Case%3A%20case-123%0AGPS'));
      expect(uri.toString(), isNot(contains('+GPS')));
    });

    test('opens the SMS app with the message', () async {
      Uri? launched;

      final sms = SmsService.coordinator(
        number: '+60123456789',
        launcher: (uri) async {
          launched = uri;
          return true;
        },
      );

      await sms.openCoordinatorComposer('Case: case-123');

      expect(launched, isNotNull);
      expect(launched!.path, '+60123456789');
      expect(Uri.decodeComponent(launched!.query), 'body=Case: case-123');
    });

    test('does not open the SMS app without a coordinator number', () async {
      var called = false;

      final sms = SmsService.coordinator(
        number: '',
        launcher: (_) async {
          called = true;
          return true;
        },
      );

      await expectLater(
        sms.openCoordinatorComposer('Case: case-123'),
        throwsStateError,
      );
      expect(called, isFalse);
    });

    test('reports when no SMS app can be opened', () async {
      final sms = SmsService.coordinator(
        number: '+60123456789',
        launcher: (_) async => false,
      );

      await expectLater(
        sms.openCoordinatorComposer('Case: case-123'),
        throwsStateError,
      );
    });
  });

  group('SmsUpdateScreen', () {
    final gps = LocationResult(
      location: ResidentLocation(
        latitude: 3.519,
        longitude: 101.911,
        accuracyMeters: 10,
        capturedAt: sentAt,
        isLastKnown: false,
      ),
    );

    Future<List<Uri>> pumpScreen(
      WidgetTester tester, {
      String? caseId,
      String number = '+60123456789',
      LocationResult? location,
      Stream<SosRequest?>? requestStream,
    }) async {
      final launched = <Uri>[];

      // A tall test screen so the whole form is built without scrolling.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: SmsUpdateScreen(
            caseId: caseId,
            clock: () => sentAt,
            smsService: SmsService.coordinator(
              number: number,
              launcher: (uri) async {
                launched.add(uri);
                return true;
              },
            ),
            getLocation: () async => location ?? gps,
            requestStream: requestStream ?? Stream<SosRequest?>.value(null),
            activeRequestTimeout: const Duration(milliseconds: 50),
          ),
        ),
      );
      await tester.pumpAndSettle();

      return launched;
    }

    testWidgets('preview shows case ID and GPS', (tester) async {
      await pumpScreen(tester, caseId: 'case-123');

      expect(find.textContaining('Case: case-123'), findsOneWidget);
      expect(find.textContaining('GPS: 3.519000,101.911000'), findsOneWidget);
    });

    testWidgets('preview updates with the typed note', (tester) async {
      await pumpScreen(tester, caseId: 'case-123');

      await tester.enterText(
        find.byKey(const ValueKey('sms_update_note')),
        'Two children with us',
      );
      await tester.pump();

      expect(
        find.textContaining('Update: Two children with us'),
        findsOneWidget,
      );
    });

    testWidgets('uses the active request case ID', (tester) async {
      await pumpScreen(
        tester,
        requestStream: Stream<SosRequest?>.value(
          SosRequest(
            id: 'active-456',
            residentId: 'resident-1',
            status: 'assigned',
            emergencyType: 'flood',
            description: 'Water rising',
            location: 'Bentong',
            peopleAffected: 2,
            medicalEmergency: false,
            createdAt: sentAt,
          ),
        ),
      );

      expect(find.textContaining('Case: active-456'), findsOneWidget);
    });

    testWidgets('asks for the case ID when no active case is found', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(
        find.byKey(const ValueKey('sms_update_case_input')),
        findsOneWidget,
      );

      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('sms_update_open_sms')),
      );
      expect(button.onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('sms_update_case_input')),
        'typed-789',
      );
      await tester.pump();

      expect(find.textContaining('Case: typed-789'), findsOneWidget);
    });

    testWidgets('Open SMS app opens the coordinator SMS', (tester) async {
      final launched = await pumpScreen(tester, caseId: 'case-123');

      await tester.ensureVisible(
        find.byKey(const ValueKey('sms_update_open_sms')),
      );
      await tester.tap(find.byKey(const ValueKey('sms_update_open_sms')));
      await tester.pumpAndSettle();

      expect(launched, hasLength(1));
      expect(launched.single.path, '+60123456789');

      final body = Uri.decodeComponent(launched.single.query);
      expect(body, contains('Case: case-123'));
      expect(body, contains('GPS: 3.519000,101.911000'));
    });

    testWidgets('button is disabled without a coordinator number', (
      tester,
    ) async {
      final launched = await pumpScreen(tester, caseId: 'case-123', number: '');

      expect(
        find.byKey(const ValueKey('sms_update_not_configured')),
        findsOneWidget,
      );

      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('sms_update_open_sms')),
      );
      expect(button.onPressed, isNull);
      expect(launched, isEmpty);
    });

    testWidgets('shows GPS unavailable when there is no location', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        caseId: 'case-123',
        location: const LocationResult(
          location: null,
          issue: LocationIssue.permissionDenied,
        ),
      );

      expect(find.text('GPS unavailable'), findsOneWidget);
      expect(
        find.textContaining('Case: case-123\nGPS: Unavailable'),
        findsOneWidget,
      );
    });
  });

  group('Active request card', () {
    testWidgets('SMS update button opens the screen with the case ID', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.smsUpdate) {
              return MaterialPageRoute<void>(
                builder: (_) =>
                    Scaffold(body: Text('SMS for ${settings.arguments}')),
              );
            }
            return null;
          },
          home: Scaffold(
            body: ActiveRequestCard(
              requestStream: Stream<SosRequest?>.value(
                SosRequest(
                  id: 'card-321',
                  residentId: 'resident-1',
                  status: 'on_the_way',
                  emergencyType: 'flood',
                  description: 'Water rising',
                  location: 'Bentong',
                  peopleAffected: 1,
                  medicalEmergency: false,
                  createdAt: sentAt,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('active_request_sms_update')));
      await tester.pumpAndSettle();

      expect(find.text('SMS for card-321'), findsOneWidget);
    });
  });
}
