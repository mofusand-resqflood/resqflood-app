// RQF-389: duplicate case linking and ETA delay broadcast.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/eta_delay_banner.dart';
import 'package:resqflood_app/models/rescue_case.dart';
import 'package:resqflood_app/services/case_service.dart';
import 'package:resqflood_app/services/case_update_service.dart';

RescueCase _case(
  String id, {
  double? lat,
  double? lng,
  String status = 'pending',
  String? duplicateOf,
}) => RescueCase(
  id: id,
  caseRef: 'CASE-$id',
  title: 'Case $id',
  priority: 'P2',
  status: status,
  latitude: lat,
  longitude: lng,
  isDuplicate: duplicateOf != null,
  isOfflineSync: false,
  createdAt: DateTime.utc(2026, 12, 24, 8),
  duplicateOfCaseId: duplicateOf,
);

Map<String, dynamic> _row(
  String type,
  DateTime at, {
  Object? minutes,
  String message = '',
}) => {
  'update_type': type,
  'created_at': at.toUtc().toIso8601String(),
  'eta_delay_minutes': minutes,
  'message': message,
};

void main() {
  group('RescueCase duplicate link', () {
    test('reads the primary case id', () {
      final c = RescueCase.fromJson({
        'id': 'a',
        'case_ref': 'CASE-A',
        'title': 'Flood',
        'priority': 'P1',
        'status': 'pending',
        'is_duplicate': true,
        'is_offline_sync': false,
        'created_at': '2026-12-24T08:00:00Z',
        'duplicate_of_case_id': 'primary-1',
      });

      expect(c.isLinkedDuplicate, isTrue);
      expect(c.duplicateOfCaseId, 'primary-1');
      expect(c.toJson()['duplicate_of_case_id'], 'primary-1');
    });

    test('a case with no link is not a linked duplicate', () {
      expect(_case('a').isLinkedDuplicate, isFalse);
      expect(_case('a', duplicateOf: '  ').isLinkedDuplicate, isFalse);
    });
  });

  group('CaseService duplicate rules', () {
    test('only a dispatcher or team lead can link', () {
      CaseService.ensureCanLinkDuplicate('dispatcher');
      CaseService.ensureCanLinkDuplicate('team_lead');
      for (final role in ['first_responder', 'field_responder', null, '']) {
        expect(() => CaseService.ensureCanLinkDuplicate(role), throwsException);
      }
    });

    test('a clean link is allowed', () {
      CaseService.ensureCanLink(
        duplicate: {'id': 'd', 'duplicate_of_case_id': null},
        primary: {'id': 'p', 'duplicate_of_case_id': null},
        duplicateHasDuplicates: false,
      );
    });

    test('a missing case, a second link or a chain is refused', () {
      expect(
        () => CaseService.ensureCanLink(
          duplicate: null,
          primary: {'id': 'p'},
          duplicateHasDuplicates: false,
        ),
        throwsException,
      );
      expect(
        () => CaseService.ensureCanLink(
          duplicate: {'id': 'd', 'duplicate_of_case_id': 'x'},
          primary: {'id': 'p', 'duplicate_of_case_id': null},
          duplicateHasDuplicates: false,
        ),
        throwsException,
      );
      expect(
        () => CaseService.ensureCanLink(
          duplicate: {'id': 'd', 'duplicate_of_case_id': null},
          primary: {'id': 'p', 'duplicate_of_case_id': 'x'},
          duplicateHasDuplicates: false,
        ),
        throwsException,
      );
      expect(
        () => CaseService.ensureCanLink(
          duplicate: {'id': 'd', 'duplicate_of_case_id': null},
          primary: {'id': 'p', 'duplicate_of_case_id': null},
          duplicateHasDuplicates: true,
        ),
        throwsException,
      );
    });

    test('candidates are open, not linked, not itself, nearest first', () {
      final current = _case('me', lat: 3.1000, lng: 101.6000);
      final near = _case('near', lat: 3.1005, lng: 101.6000);
      final far = _case('far', lat: 3.2000, lng: 101.7000);
      final noLocation = _case('nowhere');
      final resolved = _case('done', lat: 3.1, lng: 101.6, status: 'resolved');
      final linked = _case('linked', lat: 3.1, lng: 101.6, duplicateOf: 'x');

      final result = CaseService().duplicateCandidates([
        far,
        noLocation,
        current,
        resolved,
        linked,
        near,
      ], current);

      expect(result.map((c) => c.id), ['near', 'far', 'nowhere']);
    });

    test('distance is in metres', () {
      final a = _case('a', lat: 3.1000, lng: 101.6000);
      final b = _case('b', lat: 3.1010, lng: 101.6000);

      // 0.001 degree of latitude is about 111 m.
      expect(CaseService.distanceMeters(a, b), closeTo(111, 2));
      expect(CaseService.distanceMeters(a, _case('c')), isNull);
    });
  });

  group('ETA delay rules', () {
    test('the update text has the delay and the reason', () {
      expect(CaseService.etaDelayMessage(30, null), 'ETA delayed by 30 min');
      expect(CaseService.etaDelayMessage(30, '  '), 'ETA delayed by 30 min');
      expect(
        CaseService.etaDelayMessage(45, ' blocked bridge '),
        'ETA delayed by 45 min — blocked bridge',
      );
    });

    test('the delay must be between 1 and 720 minutes', () {
      CaseService.ensureValidDelay(1);
      CaseService.ensureValidDelay(720);
      expect(() => CaseService.ensureValidDelay(0), throwsException);
      expect(() => CaseService.ensureValidDelay(-5), throwsException);
      expect(() => CaseService.ensureValidDelay(721), throwsException);
    });
  });

  group('Resident ETA delay notice', () {
    late StreamController<List<Map<String, dynamic>>> rows;
    late CaseUpdateService service;

    setUp(() {
      rows = StreamController<List<Map<String, dynamic>>>();
      service = CaseUpdateService.forTesting(
        streamFactory: (_) => rows.stream,
        residentUpdateWriter: (_, _) async {},
      );
    });

    // Not awaited: close() only finishes once a listener has read the end.
    tearDown(() {
      rows.close();
    });

    Future<EtaDelayNotice?> latest(List<Map<String, dynamic>> data) async {
      final future = service.watchEtaDelay('request-1').first;
      rows.add(data);
      return future;
    }

    test('is null when there is no ETA delay', () async {
      final notice = await latest([
        _row('status', DateTime.utc(2026, 12, 24, 8)),
        _row('note', DateTime.utc(2026, 12, 24, 9)),
      ]);

      expect(notice, isNull);
    });

    test('shows the newest delay with its reason', () async {
      final notice = await latest([
        _row(
          'eta_delay',
          DateTime.utc(2026, 12, 24, 8),
          minutes: 15,
          message: 'ETA delayed by 15 min',
        ),
        _row(
          'eta_delay',
          DateTime.utc(2026, 12, 24, 9),
          minutes: 45,
          message: 'ETA delayed by 45 min — blocked bridge',
        ),
        _row('status', DateTime.utc(2026, 12, 24, 10)),
      ]);

      expect(notice!.delayMinutes, 45);
      expect(notice.reason, 'blocked bridge');
      expect(notice.createdAt, DateTime.utc(2026, 12, 24, 9));
    });

    test('ignores a delay row with no valid minutes', () async {
      final notice = await latest([
        _row('eta_delay', DateTime.utc(2026, 12, 24, 8), minutes: null),
        _row('eta_delay', DateTime.utc(2026, 12, 24, 9), minutes: 0),
      ]);

      expect(notice, isNull);
    });

    testWidgets('the banner shows the delay, reason and time', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EtaDelayBanner(
              notice: EtaDelayNotice(
                delayMinutes: 45,
                reason: 'blocked bridge',
                createdAt: DateTime(2026, 12, 24, 14, 5),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('eta_delay_banner')), findsOneWidget);
      expect(
        find.text('Your rescue team is delayed by 45 min'),
        findsOneWidget,
      );
      expect(find.text('blocked bridge'), findsOneWidget);
      expect(find.textContaining('2:05 PM'), findsOneWidget);
    });
  });
}
