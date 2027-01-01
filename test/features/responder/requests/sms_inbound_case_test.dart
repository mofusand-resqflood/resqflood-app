import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/reports/widgets/operational_quality_card.dart';
import 'package:resqflood_app/models/rescue_case.dart';

void main() {
  group('RQF-384 SMS & Offline-Origin RescueCase support', () {
    test('RescueCase.fromJson marks source=sms as SMS and offline origin', () {
      final smsCase = RescueCase.fromJson({
        'id': '11111111-1111-4111-8111-111111111111',
        'case_ref': 'RQF-9001',
        'help_type': 'Evacuation',
        'priority': 'P1',
        'status': 'pending',
        'source': 'sms',
        'people_count': 4,
        'latitude': 1.492659,
        'longitude': 103.741359,
        'description': '[SMS Ref: RQF-9001] · Location: Kampung Melayu Majidee',
        'created_at': '2026-12-15T08:00:00Z',
      });

      expect(smsCase.source, 'sms');
      expect(smsCase.isSmsOrigin, isTrue);
      expect(smsCase.isOfflineSync, isTrue);
      expect(smsCase.toJson()['source'], 'sms');
    });

    testWidgets(
      'OperationalQualityCard reports SMS and offline-sync origin totals',
      (tester) async {
        final cases = [
          RescueCase(
            id: '1',
            caseRef: 'RQF-1',
            title: 'SMS SOS',
            priority: 'P1',
            status: 'pending',
            isDuplicate: false,
            isOfflineSync: true,
            source: 'sms',
            createdAt: DateTime(2026, 12, 15),
          ),
          RescueCase(
            id: '2',
            caseRef: 'RQF-2',
            title: 'Offline Sync SOS',
            priority: 'P2',
            status: 'assigned',
            assignedTeamId: 'TEAM-1',
            isDuplicate: false,
            isOfflineSync: true,
            source: 'offline_sync',
            createdAt: DateTime(2026, 12, 15),
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: OperationalQualityCard(cases: cases)),
          ),
        );

        expect(find.text('Offline-Origin'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('1 SMS · 1 sync'), findsOneWidget);
      },
    );
  });
}
