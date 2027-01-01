import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/deliver/deliver_screen.dart';
import 'package:resqflood_app/features/shelter/deliver/widgets/dropoff_team_card.dart';
import 'package:resqflood_app/models/convoy.dart';

void main() {
  group('RQF-421 Convoy model & DropoffTeamCard', () {
    test(
      'Convoy.fromJson leaves drop-off fields empty when the database has none',
      () {
        final convoy = Convoy.fromJson({
          'id': '50000000-0000-4000-8000-000000000001',
          'code': 'CONVOY-001',
          'status': 'en_route',
          'vehicle_count': 2,
          'driver_names': ['Driver Hassan', 'Driver Lim'],
        });

        expect(convoy.code, 'CONVOY-001');
        expect(convoy.destinationPps, isEmpty);
        expect(convoy.destinationAddress, isEmpty);
        expect(convoy.radioChannel, isEmpty);
        expect(convoy.driverNames, ['Driver Hassan', 'Driver Lim']);
        expect(convoy.displayVehicles, ['2 convoy vehicles']);
      },
    );

    testWidgets(
      'DropoffTeamCard shows PPS address, radio channel, drivers, vehicles, and cargo',
      (tester) async {
        final sample = Convoy.sample();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DropoffTeamCard(convoy: sample),
              ),
            ),
          ),
        );

        expect(find.byKey(const Key('dropoff_team_card')), findsOneWidget);
        expect(find.text('Drop-off & Team Info'), findsOneWidget);
        expect(find.text('CONVOY-001 · En route'), findsOneWidget);
        expect(find.text('SMK Shah Alam Shelter'), findsOneWidget);
        expect(
          find.text('Jalan Pendidikan 1, Shah Alam, Selangor'),
          findsOneWidget,
        );
        expect(find.text('CH-4 (156.8 MHz)'), findsOneWidget);
        expect(find.text('Driver Hassan, Driver Lim'), findsOneWidget);
        expect(
          find.text('4WD Hilux (WXY 4210) · Lorry 3-Ton (VAB 8821)'),
          findsOneWidget,
        );
        expect(find.text('Rice · 200 kg'), findsOneWidget);
        expect(find.text('Bottled Water · 500 bottles'), findsOneWidget);
        expect(find.text('Blankets · 100 pcs'), findsOneWidget);
      },
    );

    testWidgets(
      'DropoffTeamCard says Not set instead of inventing a place or radio channel',
      (tester) async {
        const convoy = Convoy(
          id: 'c1',
          code: 'CONVOY-009',
          status: 'planned',
          vehicleCount: 1,
          driverNames: ['Driver Aiman'],
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DropoffTeamCard(convoy: convoy),
              ),
            ),
          ),
        );

        expect(find.text('Not set'), findsNWidgets(2));
        expect(find.text('SMK Shah Alam Shelter'), findsNothing);
        expect(find.text('CH-4 (156.8 MHz)'), findsNothing);
        expect(find.text('Driver Aiman'), findsOneWidget);
        expect(find.text('1 convoy vehicle'), findsOneWidget);
      },
    );

    testWidgets(
      'DeliverScreen renders both DropoffTeamCard and DeliveryStepper',
      (tester) async {
        final sample = Convoy.sample();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DeliverScreen(
                convoyStream: Stream<Convoy?>.value(sample).asBroadcastStream(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dropoff_team_card')), findsOneWidget);
        expect(find.byKey(const Key('delivery_stepper')), findsOneWidget);
        expect(find.text('CH-4 (156.8 MHz)'), findsOneWidget);
        expect(find.text('Driver Hassan, Driver Lim'), findsOneWidget);
      },
    );
  });
}
