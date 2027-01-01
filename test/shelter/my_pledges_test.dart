import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/features/shelter/home/home_screen.dart';
import 'package:resqflood_app/features/shelter/pledge/my_pledges_screen.dart';
import 'package:resqflood_app/models/aid_pledge.dart';
import 'package:resqflood_app/services/dashboard_metrics_service.dart';
import 'package:resqflood_app/services/pledge_service.dart';

typedef Rows = List<Map<String, dynamic>>;

/// A row as Supabase Realtime sends it.
Map<String, dynamic> _row(String id, String status) => {
  'id': id,
  'item_name': 'Rice',
  'aid_type': 'Rice $id',
  'quantity': 200,
  'unit': 'kg',
  'destination_pps': 'SMK Shah Alam Shelter',
  'delivery_time': '2026-12-24T10:00:00Z',
  'created_at': '2026-12-24T08:00:00Z',
  'status': status,
};

class _EmptyMetricsService extends DashboardMetricsService {
  @override
  Stream<DashboardMetrics> watchMetrics({String? shelterId}) =>
      Stream.value(const DashboardMetrics());
}

Finder _status(String id, String label) => find.descendant(
  of: find.byKey(Key('my_pledge_status_$id')),
  matching: find.text(label),
);

void main() {
  group('RQF-429 My Pledges', () {
    late StreamController<Rows> rows;
    late int subscriptions;
    late PledgeService service;

    setUp(() {
      subscriptions = 0;
      rows = StreamController<Rows>.broadcast();
      service = PledgeService(
        overrideCreate: (pledge) async => pledge,
        overrideWatch: () {
          subscriptions++;
          return rows.stream;
        },
      );
    });

    tearDown(() => rows.close());

    Future<void> open(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(home: MyPledgesScreen(pledgeService: service)),
    );

    Future<void> send(WidgetTester tester, Rows data) async {
      rows.add(data);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('chip follows Offered, Accepted and Delivered live', (
      tester,
    ) async {
      await open(tester);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await send(tester, [_row('a', 'pledged'), _row('b', 'pledged')]);
      expect(find.text('Rice a (200 kg)'), findsOneWidget);
      expect(_status('a', 'Offered'), findsOneWidget);

      await send(tester, [_row('a', 'in_transit'), _row('b', 'pledged')]);
      expect(_status('a', 'Accepted'), findsOneWidget);
      expect(_status('b', 'Offered'), findsOneWidget);

      await send(tester, [_row('a', 'delivered'), _row('b', 'pledged')]);
      expect(_status('a', 'Delivered'), findsOneWidget);
      expect(_status('b', 'Offered'), findsOneWidget);
      expect(subscriptions, 1);
    });

    testWidgets('shows a message when there are no pledges', (tester) async {
      await open(tester);
      await send(tester, []);
      expect(find.byKey(const Key('my_pledges_empty')), findsOneWidget);
    });

    testWidgets('an error keeps the last list, and Retry connects again', (
      tester,
    ) async {
      await open(tester);
      await send(tester, [_row('a', 'pledged')]);

      rows.addError(Exception('offline'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('my_pledges_error')), findsOneWidget);
      expect(_status('a', 'Offered'), findsOneWidget);

      await tester.tap(find.byKey(const Key('my_pledges_retry')));
      await tester.pump();
      await send(tester, [_row('a', 'in_transit')]);
      expect(subscriptions, 2);
      expect(find.byKey(const Key('my_pledges_error')), findsNothing);
      expect(_status('a', 'Accepted'), findsOneWidget);
    });

    testWidgets('a pledge without RQF-427 fields shows no made-up time', (
      tester,
    ) async {
      await open(tester);
      await send(tester, [
        {
          'id': 'old',
          'item_name': 'Blankets',
          'quantity': 100,
          'unit': 'pcs',
          'status': 'pledged',
        },
      ]);
      expect(find.text('Blankets (100 pcs)'), findsOneWidget);
      expect(find.textContaining(' · '), findsNothing);
    });

    testWidgets('Active Pledges on Home opens the pledges route', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          routes: {
            AppRoutes.shelterPledges: (_) =>
                MyPledgesScreen(pledgeService: service),
          },
          home: Scaffold(
            body: HomeScreen(
              pledgeService: service,
              dashboardMetricsService: _EmptyMetricsService(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('metric_active_pledges')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MyPledgesScreen), findsOneWidget);
    });

    test('a live status also updates the pledges listed on Home', () async {
      final created = await service.create(
        AidPledge(
          id: 'a',
          aidType: 'Rice',
          category: 'Food & Water',
          quantity: 200,
          unit: 'kg',
          targetArea: 'Shah Alam, Selangor',
          destinationPps: 'SMK Shah Alam Shelter',
          deliveryTime: DateTime(2026, 12, 24, 18),
        ),
      );
      expect(created.status, AidPledge.statusOffered);

      final first = service.watchPledges().first;
      rows.add([_row('a', 'in_transit')]);
      await first;
      expect(service.pledges.single.status, AidPledge.statusAccepted);
    });

    test('statuses map to the database values and back', () {
      const pairs = {
        AidPledge.statusOffered: 'pledged',
        AidPledge.statusAccepted: 'in_transit',
        AidPledge.statusDelivered: 'delivered',
        AidPledge.statusCancelled: 'cancelled',
      };
      pairs.forEach((shown, stored) {
        expect(AidPledge.toDbStatus(shown), stored);
        expect(AidPledge.fromDbStatus(stored), shown);
      });
    });
  });
}
