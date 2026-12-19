import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:resqflood_app/features/shelter/checkin/shelter_checkin_sheet.dart';
import 'package:resqflood_app/features/shelter/home/widgets/quick_launchpad.dart';
import 'package:resqflood_app/features/shelter/occupancy/occupancy_sheet.dart';
import 'package:resqflood_app/features/shelter/profile/org_profile_sheet.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});

    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'sb_publishable_test-key',
    );
  });

  Future<void> pumpLaunchpad(WidgetTester tester) async {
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
    testWidgets('Shelter Check-in button opens the check-in sheet', (
      tester,
    ) async {
      await pumpLaunchpad(tester);
      await tapAndOpen(tester, 'home_quick_checkin_button');

      expect(find.byType(ShelterCheckinSheet), findsOneWidget);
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
  });
}
