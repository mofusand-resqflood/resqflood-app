// ResQFlood | Shelter Manager | RQF-412 Active delivery card
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/home/widgets/active_delivery_card.dart';
import 'package:resqflood_app/models/convoy.dart';

Widget _host(Stream<Convoy?> stream, {VoidCallback? onOpen}) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: ActiveDeliveryCard(
          convoyStream: stream,
          onOpenLiveTracking: onOpen,
        ),
      ),
    ),
  );
}

Convoy _sampleConvoy() {
  return Convoy(
    id: 'c-1',
    code: 'CV-001',
    status: 'en_route',
    vehicleCount: 2,
    driverNames: const ['Aiman', 'Siti'],
    etaAt: DateTime.now().add(const Duration(minutes: 30)),
    steps: const [
      ConvoyStep(stepOrder: 1, label: 'Planned', status: 'arrived'),
      ConvoyStep(stepOrder: 2, label: 'Loaded', status: 'arrived'),
      ConvoyStep(stepOrder: 3, label: 'En route', status: 'pending'),
      ConvoyStep(stepOrder: 4, label: 'Arrived', status: 'pending'),
      ConvoyStep(stepOrder: 5, label: 'Delivered', status: 'pending'),
    ],
  );
}

void main() {
  testWidgets('no convoy shows the empty message', (tester) async {
    await tester.pumpWidget(_host(Stream<Convoy?>.value(null)));
    await tester.pump();

    expect(find.byKey(const Key('active_delivery_empty')), findsOneWidget);
    expect(find.text('No active delivery right now.'), findsOneWidget);
    expect(find.byKey(const Key('active_delivery_open_deliver')), findsNothing);
  });

  testWidgets('finished convoy is treated as no active delivery', (
    tester,
  ) async {
    const arrived = Convoy(id: 'c-2', code: 'CV-002', status: 'arrived');
    await tester.pumpWidget(_host(Stream<Convoy?>.value(arrived)));
    await tester.pump();

    expect(find.byKey(const Key('active_delivery_empty')), findsOneWidget);
  });

  testWidgets('active convoy shows status, drivers, ETA and 5 steps', (
    tester,
  ) async {
    await tester.pumpWidget(_host(Stream<Convoy?>.value(_sampleConvoy())));
    await tester.pump();

    expect(find.text('En route'), findsWidgets);
    expect(find.text('Volunteer drivers: Aiman, Siti'), findsOneWidget);
    expect(find.textContaining('ETA '), findsOneWidget);
    for (var i = 1; i <= 5; i++) {
      expect(find.byKey(Key('active_delivery_step_$i')), findsOneWidget);
    }
    // RQF-422: shows the latest reached step, with the assumed names.
    expect(find.text('Step 2 of 5: Departed Depot'), findsOneWidget);
  });

  testWidgets('link opens Live Tracking and POD', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      _host(Stream<Convoy?>.value(_sampleConvoy()), onOpen: () => opened++),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('active_delivery_open_deliver')));
    await tester.pump();

    expect(opened, 1);
  });

  test('current step falls back to convoy status when there are no steps', () {
    // RQF-422: currentStep is the number of steps reached (0 to 5).
    expect(const Convoy(id: 'a', code: 'A', status: 'planned').currentStep, 0);
    expect(const Convoy(id: 'b', code: 'B', status: 'en_route').currentStep, 2);
    expect(
      const Convoy(id: 'c', code: 'C', status: 'planned').stepLabels.length,
      5,
    );
  });

  test('Convoy.fromJson reads drivers and ETA', () {
    final convoy = Convoy.fromJson({
      'id': 'x',
      'code': 'CV-9',
      'status': 'en_route',
      'vehicle_count': 3,
      'driver_names': ['Ali', ' ', 'Mei'],
      'arrival_at': '2026-12-12T10:00:00Z',
    });
    expect(convoy.driverNames, ['Ali', 'Mei']);
    expect(convoy.vehicleCount, 3);
    expect(convoy.etaAt, isNotNull);
  });
}
