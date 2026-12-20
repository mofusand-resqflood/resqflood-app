import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/checkin/shelter_checkin_sheet.dart';
import 'package:resqflood_app/features/shelter/home/widgets/quick_launchpad.dart';
import 'package:resqflood_app/features/shelter/occupancy/occupancy_sheet.dart';
import 'package:resqflood_app/features/shelter/profile/org_profile_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});

    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'sb_publishable_test-key',
    );
  });

  Future<void> pumpLaunchpad(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: QuickLaunchpad())),
      ),
    );
  }

  Future<void> tapAndOpen(WidgetTester tester, String buttonKey) async {
    await tester.tap(find.byKey(Key(buttonKey)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('RQF-413 Quick Launchpad navigation', () {
    testWidgets('shows the three launchpad buttons', (tester) async {
      await pumpLaunchpad(tester);

      expect(find.text('Shelter Check-in'), findsOneWidget);
      expect(find.text('Occupancy'), findsOneWidget);
      expect(find.text('Org Profile'), findsOneWidget);
    });

    testWidgets('Shelter Check-in button opens the check-in sheet', (
      tester,
    ) async {
      await pumpLaunchpad(tester);
      await tapAndOpen(tester, 'home_quick_checkin_button');

      expect(find.byType(ShelterCheckinSheet), findsOneWidget);
    });

    testWidgets('Check-in goes to the Check-in tab when the app gives one', (
      tester,
    ) async {
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: QuickLaunchpad(onOpenCheckin: () => opened++),
            ),
          ),
        ),
      );

      await tapAndOpen(tester, 'home_quick_checkin_button');

      expect(opened, 1);
      expect(find.byType(ShelterCheckinSheet), findsNothing);
    });

    testWidgets('Occupancy button opens the occupancy sheet', (tester) async {
      await pumpLaunchpad(tester);
      await tapAndOpen(tester, 'home_quick_occupancy_button');

      expect(find.byType(OccupancySheet), findsOneWidget);
    });

    testWidgets('Org Profile button opens the organisation profile sheet', (
      tester,
    ) async {
      await pumpLaunchpad(tester);
      await tapAndOpen(tester, 'home_quick_org_profile_button');

      expect(find.byType(OrgProfileSheet), findsOneWidget);
    });

    testWidgets('the older quick actions are still there', (tester) async {
      await pumpLaunchpad(tester);

      expect(find.byKey(const Key('home_quick_pledge_button')), findsOneWidget);
      expect(find.byKey(const Key('home_quick_needs_button')), findsOneWidget);
      expect(find.byKey(const Key('home_quick_stock_button')), findsOneWidget);
    });
  });
}
