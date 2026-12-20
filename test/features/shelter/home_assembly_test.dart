import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/home/home_screen.dart';
import 'package:resqflood_app/features/shelter/home/widgets/active_delivery_card.dart';
import 'package:resqflood_app/features/shelter/home/widgets/quick_launchpad.dart';
import 'package:resqflood_app/features/shelter/home/widgets/top_need_card.dart';
import 'package:resqflood_app/models/aid_pledge.dart';
import 'package:resqflood_app/services/dashboard_metrics_service.dart';
import 'package:resqflood_app/services/pledge_service.dart';

class _EmptyMetricsService extends DashboardMetricsService {
  @override
  Stream<DashboardMetrics> watchMetrics({String? shelterId}) => Stream.value(
    DashboardMetrics.fromRows(
      shelterId: shelterId,
      pledges: const [],
      households: const [],
      shelters: const [],
      stockItems: const [],
    ),
  );
}

void main() {
  group('RQF-413 Home screen assembly', () {
    testWidgets('Home shows active delivery, launchpad, top need and pledges', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final pledges = PledgeService(overrideCreate: (pledge) async => pledge);
      await pledges.create(
        AidPledge(
          aidType: 'Blankets',
          category: 'Bedding & Shelter',
          quantity: 20,
          unit: 'pcs',
          targetArea: 'Shah Alam, Selangor',
          destinationPps: 'SMK Shah Alam Shelter',
          deliveryTime: DateTime(2026, 12, 20, 10),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              pledgeService: pledges,
              dashboardMetricsService: _EmptyMetricsService(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ActiveDeliveryCard), findsOneWidget);
      expect(find.byType(QuickLaunchpad), findsOneWidget);
      expect(find.byType(TopNeedCard), findsOneWidget);
      expect(find.text('Registered Aid Pledges (1)'), findsOneWidget);
    });

    testWidgets('Home sends the Check-in button to the Check-in tab', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              pledgeService: PledgeService(),
              dashboardMetricsService: _EmptyMetricsService(),
              onOpenHouseholds: () => opened++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('home_quick_checkin_button')),
      );
      await tester.tap(find.byKey(const Key('home_quick_checkin_button')));
      await tester.pump();

      expect(opened, 1);
    });
  });
}
