import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/profile/widgets/volunteers_list.dart';
import 'package:resqflood_app/services/org_profile_service.dart';

void main() {
  final referenceNow = DateTime.utc(2027, 1, 2, 12, 0, 0);

  group('RQF-449 fatigue threshold & row parsing', () {
    test('does not flag volunteer under 12 hours', () {
      final started = referenceNow.subtract(
        const Duration(hours: 11, minutes: 59),
      );
      expect(
        OrgProfileService.isFatigued(
          isOnShift: true,
          shiftStartedAt: started,
          now: referenceNow,
        ),
        isFalse,
      );
    });

    test('does not flag volunteer at exactly 12 hours', () {
      final started = referenceNow.subtract(const Duration(hours: 12));
      expect(
        OrgProfileService.isFatigued(
          isOnShift: true,
          shiftStartedAt: started,
          now: referenceNow,
        ),
        isFalse,
      );
    });

    test('flags volunteer strictly over 12 continuous hours', () {
      final started = referenceNow.subtract(
        const Duration(hours: 12, seconds: 1),
      );
      expect(
        OrgProfileService.isFatigued(
          isOnShift: true,
          shiftStartedAt: started,
          now: referenceNow,
        ),
        isTrue,
      );
    });

    test('does not flag resting volunteer with old start timestamp', () {
      final started = referenceNow.subtract(const Duration(hours: 16));
      expect(
        OrgProfileService.isFatigued(
          isOnShift: false,
          shiftStartedAt: started,
          now: referenceNow,
        ),
        isFalse,
      );
      expect(
        OrgProfileService.activeShiftDuration(
          isOnShift: false,
          shiftStartedAt: started,
          now: referenceNow,
        ),
        isNull,
      );
    });

    test('clamps negative clock skew to zero duration', () {
      final futureStart = referenceNow.add(const Duration(minutes: 5));
      expect(
        OrgProfileService.activeShiftDuration(
          isOnShift: true,
          shiftStartedAt: futureStart,
          now: referenceNow,
        ),
        Duration.zero,
      );
    });

    test('parses shift fields from volunteers DB row', () {
      final volunteer = OrgProfileService.volunteerFromRow({
        'id': 'vol-1',
        'display_name': 'Aina Rahman',
        'skills': ['First Aid', 'Boat Driver'],
        'is_on_shift': true,
        'shift_started_at': '2027-01-01T22:00:00Z',
        'shift_ended_at': null,
      });

      expect(volunteer.id, 'vol-1');
      expect(volunteer.name, 'Aina Rahman');
      expect(volunteer.skills, ['First Aid', 'Boat Driver']);
      expect(volunteer.isOnShift, isTrue);
      expect(volunteer.isFatiguedAt(referenceNow), isTrue);
    });

    test('filters active, resting, and convoy-eligible volunteers', () {
      final volunteers = [
        OrgVolunteer(
          id: 'v1',
          name: 'Aina',
          skills: const ['First Aid'],
          isOnShift: true,
          shiftStartedAt: referenceNow.subtract(const Duration(hours: 4)),
        ),
        OrgVolunteer(
          id: 'v2',
          name: 'Bala',
          skills: const ['Logistics'],
          isOnShift: true,
          shiftStartedAt: referenceNow.subtract(const Duration(hours: 13)),
        ),
        OrgVolunteer(
          id: 'v3',
          name: 'Chong',
          skills: const ['Medical'],
          isOnShift: false,
          shiftStartedAt: referenceNow.subtract(const Duration(hours: 10)),
          shiftEndedAt: referenceNow.subtract(const Duration(hours: 2)),
        ),
      ];

      expect(
        OrgProfileService.filterByShiftStatus(
          volunteers,
          VolunteerShiftFilter.active,
        ).map((v) => v.id),
        ['v1', 'v2'],
      );
      expect(
        OrgProfileService.filterByShiftStatus(
          volunteers,
          VolunteerShiftFilter.resting,
        ).map((v) => v.id),
        ['v3'],
      );
      expect(
        OrgProfileService.eligibleForConvoy(
          volunteers,
          now: referenceNow,
        ).map((v) => v.id),
        ['v1'],
      );
    });
  });

  testWidgets(
    'shows Fatigue Warning, filters Active vs Resting, and toggles shift',
    (tester) async {
      final volunteers = [
        OrgVolunteer(
          id: 'v1',
          name: 'Aina Rahman',
          skills: const ['First Aid'],
          isOnShift: true,
          shiftStartedAt: referenceNow.subtract(
            const Duration(hours: 5, minutes: 30),
          ),
        ),
        OrgVolunteer(
          id: 'v2',
          name: 'Bala Nair',
          skills: const ['Logistics'],
          isOnShift: true,
          shiftStartedAt: referenceNow.subtract(
            const Duration(hours: 13, minutes: 15),
          ),
        ),
        OrgVolunteer(
          id: 'v3',
          name: 'Chong Wei',
          skills: const ['Medical'],
          isOnShift: false,
          shiftStartedAt: referenceNow.subtract(const Duration(hours: 14)),
          shiftEndedAt: referenceNow.subtract(const Duration(hours: 6)),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VolunteersList(
                volunteers: volunteers,
                nowProvider: () => referenceNow,
                enableAutoRefresh: false,
                onToggleShift: (volunteer, turnOn) async {
                  return volunteer.copyWith(
                    isOnShift: turnOn,
                    shiftStartedAt: turnOn
                        ? referenceNow
                        : volunteer.shiftStartedAt,
                    shiftEndedAt: turnOn ? null : referenceNow,
                    clearShiftEndedAt: turnOn,
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('Active duration: 5h 30m'), findsOneWidget);
      expect(find.textContaining('Active duration: 13h 15m'), findsOneWidget);
      expect(find.text('Fatigue Warning'), findsOneWidget);

      // Filter to Active and confirm convoy-ready summary
      await tester.tap(find.text('Active (2)'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ready for convoy: 1 · Needs rotation (12h+): 1'),
        findsOneWidget,
      );
      expect(find.text('Chong Wei'), findsNothing);

      // Filter to Resting
      await tester.tap(find.text('Resting (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Chong Wei'), findsOneWidget);
      expect(find.text('Aina Rahman'), findsNothing);

      // Toggle Chong Wei On Shift -> moves to Active and clears Fatigue
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Active (3)'), findsOneWidget);
      expect(find.text('Resting (0)'), findsOneWidget);
    },
  );
}
