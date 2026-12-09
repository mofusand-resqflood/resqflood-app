import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/request_progress_stepper.dart';

void main() {
  const milestoneTitles = [
    'Request Acknowledged',
    'Team Assigned',
    'On the Way',
    'Rescue Completed',
  ];

  Future<void> pumpStepper(
    WidgetTester tester, {
    required String status,
    Map<String, DateTime> milestoneTimes = const {},
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RequestProgressStepper(
            status: status,
            milestoneTimes: milestoneTimes,
          ),
        ),
      ),
    );
  }

  group('RequestProgressStepper milestones', () {
    testWidgets('displays all four milestones', (tester) async {
      await pumpStepper(tester, status: 'pending');

      for (final title in milestoneTitles) {
        expect(find.text(title), findsOneWidget);
      }
    });

    testWidgets('pending status waits for the first milestone', (tester) async {
      await pumpStepper(tester, status: 'pending');

      expect(find.text('Waiting for update'), findsNWidgets(4));
    });

    final statusProgress = {
      'acknowledged': 0,
      'assigned': 1,
      'on_the_way': 2,
      'on_scene': 2,
      'transporting': 2,
      'rescued': 3,
    };

    for (final entry in statusProgress.entries) {
      testWidgets('${entry.key} maps to the correct progress', (tester) async {
        await pumpStepper(tester, status: entry.key);

        final completedCount = entry.value + 1;

        expect(
          find.text('Waiting for update'),
          findsNWidgets(4 - completedCount),
        );

        expect(find.text('Time not recorded'), findsNWidgets(completedCount));
      });
    }

    testWidgets('unknown status does not mark milestones complete', (
      tester,
    ) async {
      await pumpStepper(tester, status: 'unknown_status');

      expect(find.text('Waiting for update'), findsNWidgets(4));
      expect(find.text('Time not recorded'), findsNothing);
    });

    testWidgets('displays recorded milestone timestamps', (tester) async {
      final acknowledgedAt = DateTime(2026, 12, 2, 10);
      final assignedAt = DateTime(2026, 12, 2, 10, 15);

      await pumpStepper(
        tester,
        status: 'assigned',
        milestoneTimes: {
          'acknowledged': acknowledgedAt,
          'assigned': assignedAt,
        },
      );

      expect(find.textContaining('10:00 AM'), findsOneWidget);
      expect(find.textContaining('10:15 AM'), findsOneWidget);
      expect(find.text('Waiting for update'), findsNWidgets(2));
    });

    testWidgets('shows missing timestamp without inventing a time', (
      tester,
    ) async {
      await pumpStepper(tester, status: 'assigned');

      expect(find.text('Time not recorded'), findsNWidgets(2));
    });

    testWidgets('rescued status completes all four milestones', (tester) async {
      await pumpStepper(tester, status: 'rescued');

      expect(find.text('Waiting for update'), findsNothing);
      expect(find.text('Time not recorded'), findsNWidgets(4));
    });
  });
}
